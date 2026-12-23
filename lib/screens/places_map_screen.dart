// places_map_screen.dart — 내 장소에서 찾기: 지도 위에서 출발·도착과 들를 곳을 고른다.
//   · 지도(widgets/places_map.dart): 경로선과 보라 핀. 핀이나 카드를 고르면 그곳을 들러 가는 길로 바뀐다
//   · 위쪽 줄: 출발 ⇄ 도착, 장소 고치기. 지도 첫 화면(MapTopBar)과 같은 자리·크기
//   · 아래 시트: 이동수단, 시간·요일, 갈 수 있는 곳 카드. 팀 상세 시트처럼 손잡이를 쓸어내려 닫는다
// 강조는 노랑, 보라는 지도의 핀과 경로선에만(웹 docs/design-system.md).
//   · 장소 더하기·지우기는 places_sheet.dart
// 검색 창의 '내 장소에서 찾기'로 연다. '팀 보기'를 누르면 그 PlaceHit 을 돌려주며 닫힌다.
// 웹 js/places-ui.js 와 같은 구성, 계산과 저장은 services/my_places.dart. 위치 권한은 쓰지 않는다.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/analytics.dart';
import '../services/i18n.dart';
import '../services/my_places.dart';
import '../services/place_route.dart';
import '../services/this_week.dart' show shortPlace;
import '../theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/map_detail_panel.dart' show kSheetCloseRatio;
import '../widgets/places_map.dart';
import 'places_sheet.dart';

const _days = ['월', '화', '수', '목', '금', '토', '일'];

typedef RouteLoader =
    Future<PlaceRoute?> Function(
      LatLng from,
      LatLng to,
      PlaceMode mode, {
      LatLng? via,
    });

class PlacesMapScreen extends StatefulWidget {
  final MyPlaces data;
  final List<Club> clubs;
  final List<PickupSpot> spots;

  /// 지도에서 한 곳을 고른다. 취소하면 null.
  final Future<LatLng?> Function(BuildContext) pickOnMap;
  final RouteLoader loadRoute;

  /// 테스트에서 네이버 지도 대신 쓸 것.
  final Widget Function(PlacesScene, ValueChanged<String>)? map;

  const PlacesMapScreen({
    super.key,
    required this.data,
    required this.clubs,
    required this.spots,
    required this.pickOnMap,
    this.loadRoute = loadPlaceRoute,
    this.map,
  });

  @override
  State<PlacesMapScreen> createState() => _PlacesMapScreenState();
}

class _PlacesMapScreenState extends State<PlacesMapScreen> {
  int _from = 0;
  int? _to; // null = 출발지 주변
  String? _day;
  ({List<PlaceHit> items, bool within}) _found = (items: [], within: false);
  PlaceHit? _chosen; // 들를 곳
  PlaceRoute? _route;
  PlaceRoute? _direct; // 들르지 않는 경로
  bool _loading = false;
  int _turn = 0; // 늦게 온 옛 경로가 새 경로를 덮지 않게
  PlacesScene _scene = const PlacesScene(ends: [], pins: [], fit: []);
  final _chosenKey = GlobalKey();
  final _sheetKey = GlobalKey();
  double _sheetH = 340; // 첫 프레임에 재기 전 값
  double _drag = 0;

  MyPlaces get _data => widget.data;
  MyPlace get _start => _data.list[_from];
  MyPlace? get _end => _to == null ? null : _data.list[_to!];

  @override
  void initState() {
    super.initState();
    if (_data.list.length > 1) _to = 1;
    if (_data.list.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
    } else {
      _refresh();
      _track();
    }
  }

  // 계측에는 장소를 담지 않는다
  void _track() => Track.event('places_find', {
    'mode': _data.mode.name,
    'minutes': _data.minutes,
    'on_way': _to == null ? 0 : 1,
    'results': _found.within ? _found.items.length : 0,
  });

  Future<void> _change(VoidCallback f) async {
    setState(f);
    _refresh();
    _track();
    if (await _data.save() || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('pl_save_fail'))));
  }

  // 조건이 바뀌면 후보부터 다시. 고른 곳이 아직 후보면 그대로 둔다
  void _refresh() {
    final before = _chosen?.id;
    _found = findFromPlace(
      widget.clubs,
      widget.spots,
      from: _start.at,
      to: _end?.at,
      mode: _data.mode,
      minutes: _data.minutes,
      day: _day,
    );
    _chosen = _found.items.where((h) => h.id == before).firstOrNull;
    _direct = null;
    _showRoute();
  }

  // 같은 곳을 다시 누르면 들르지 않는 길로 돌아간다
  void _choose(PlaceHit h) {
    _chosen = h.id == _chosen?.id ? null : h;
    _showRoute();
    if (_chosen == null) return;
    Track.event('places_via', {
      'mode': _data.mode.name,
      'on_way': _to == null ? 0 : 1,
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final card = _chosenKey.currentContext;
      if (card == null) return;
      Scrollable.ensureVisible(
        card,
        alignment: 0.05,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 250),
      );
    });
  }

  Future<void> _showRoute() async {
    final mine = ++_turn;
    final (a, b, via, mode) = (_start.at, _end?.at, _chosen?.at, _data.mode);
    // 주변만 볼 때는 고르기 전까지 길이 없다
    final need = b != null || via != null;
    setState(() {
      _loading = need;
      if (!need) _route = null;
      _draw();
    });
    if (!need) return;
    final direct = _direct;
    final got = await Future.wait([
      widget.loadRoute(a, b ?? via!, mode, via: b == null ? null : via),
      if (b != null && via != null && direct == null)
        widget.loadRoute(a, b, mode),
    ]);
    if (!mounted || mine != _turn) return;
    var route = got.first;
    var base = got.length > 1 ? got[1] : direct;
    if (b != null && via != null) {
      // 한쪽만 직선 어림이면 '더 걸리는 시간'이 엉터리가 된다 — 둘 다 어림으로 맞춘다
      if (route == null || base == null || base.straight) {
        route = PlaceRoute(
          PlaceRoute.estimate([a, via, b], mode).seconds,
          route?.segs ?? PlaceRoute.estimate([a, via, b], mode).segs,
          straight: true,
        );
        base = PlaceRoute.estimate([a, b], mode);
      }
    } else {
      route ??= PlaceRoute.estimate([a, b ?? via!], mode);
      base = b == null ? null : route;
    }
    setState(() {
      _loading = false;
      _route = route;
      _direct = base;
      _draw();
    });
  }

  void _draw() {
    _scene = PlacesScene(
      ends: [_start, ?_end],
      pins: [
        for (final h in _found.items)
          (
            id: h.id,
            name: h.name,
            text: tf(_to == null ? 'pl_pin' : 'pl_pin_more', {
              'n': '${h.minutes}',
            }),
            at: h.at,
          ),
      ],
      chosen: _chosen?.id,
      route: _route,
      fit: [
        _start.at,
        ?_end?.at,
        if (_chosen == null)
          for (final h in _found.items) h.at
        else ...[
          _chosen!.at,
          for (final s in _route?.segs ?? const <RouteSeg>[]) ...s.path,
        ],
      ],
    );
  }

  void _pick(String id) {
    final h = _found.items.where((h) => h.id == id).firstOrNull;
    if (h != null) _choose(h);
  }

  // ── 장소 더하기·지우기 ──
  Future<void> _edit() async {
    final before = _data.list.length;
    final added = await showAppSheet<bool>(
      context,
      background: Colors.white,
      child: PlacesSheet(data: _data, pickOnMap: widget.pickOnMap),
    );
    if (!mounted) return;
    final n = _data.list.length;
    if (n == 0) {
      Navigator.pop(context);
      return;
    }
    if (added != true && n == before) return;
    setState(() {
      // 둘째부터는 새 장소를 도착으로 잡아 가는 길을 바로 보인다
      if (added != true || _from >= n) _from = 0;
      _to = n < 2 ? null : (added == true ? n - 1 : 1);
      if (_to == _from) _from = 0;
      _route = null;
    });
    _refresh();
    _track();
  }

  // ── 시트 ──
  // 지도는 시트 바로 위까지만 깐다 — 네이버 로고가 가려지지 않고, 맞춘 경로가 다 보이게
  void _measure() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final h = _sheetKey.currentContext?.size?.height;
    if (mounted && h != null && h != _sheetH) setState(() => _sheetH = h);
  });

  void _onDragEnd(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    // 남은 높이가 60% 아래거나(팀 상세와 같은 기준) 아래로 던지면 닫힌다
    if (v > 500 || (v >= 0 && _drag > _sheetH * (1 - kSheetCloseRatio))) {
      Navigator.pop(context);
    } else {
      setState(() => _drag = 0);
    }
  }

  // ── 그리기 ──
  @override
  Widget build(BuildContext context) {
    if (_data.list.isEmpty) {
      return const Scaffold(backgroundColor: NurungjiColors.bg);
    }
    _measure();
    const corner = NurungjiRadius.sheet;
    return Scaffold(
      backgroundColor: NurungjiColors.bg,
      body: Stack(
        children: [
          Positioned.fill(
            bottom: _sheetH - corner,
            child:
                widget.map?.call(_scene, _pick) ??
                PlacesMap(scene: _scene, onPick: _pick, bottomInset: corner),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 12,
            left: 12,
            right: 12,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 436),
                child: _topRow(),
              ),
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AnimatedSlide(
              offset: Offset(0, _sheetH == 0 ? 0 : _drag / _sheetH),
              duration: _drag > 0 || MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 300),
              curve: Curves.easeOut,
              child: _sheet(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topRow() {
    final list = _data.list;
    return SizedBox(
      height: 40,
      child: Row(
        children: [
          _TopButton(
            key: const ValueKey('pl_close'),
            icon: Icons.arrow_back_ios_new_rounded,
            label: MaterialLocalizations.of(context).backButtonTooltip,
            onTap: () => Navigator.pop(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: DecoratedBox(
              decoration: _floating(BorderRadius.circular(999)),
              child: Row(
                children: [
                  Expanded(
                    child: _Pick<int>(
                      key: const ValueKey('pl_from'),
                      label: t('pl_from_label'),
                      value: _from,
                      options: {for (final (i, p) in list.indexed) i: p.name},
                      onChanged: (v) => _change(() {
                        if (_to == v) _to = _from;
                        _from = v;
                      }),
                      child: _topText,
                    ),
                  ),
                  if (_to != null)
                    Semantics(
                      button: true,
                      label: t('pl_swap'),
                      child: BounceTap(
                        key: const ValueKey('pl_swap'),
                        onTap: () => _change(() {
                          final start = _from;
                          _from = _to!;
                          _to = start;
                        }),
                        child: const CircleAvatar(
                          radius: 16,
                          backgroundColor: NurungjiColors.yellow,
                          foregroundColor: NurungjiColors.dark,
                          child: Icon(Icons.swap_horiz_rounded, size: 20),
                        ),
                      ),
                    ),
                  Expanded(
                    child: _Pick<int?>(
                      key: const ValueKey('pl_to'),
                      label: t('pl_to_label'),
                      value: _to,
                      options: {
                        null: t('pl_around'),
                        for (final (i, p) in list.indexed)
                          if (i != _from) i: p.name,
                      },
                      onChanged: (v) => _change(() => _to = v),
                      child: _topText,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          _TopButton(
            key: const ValueKey('pl_edit'),
            icon: Icons.add_home_outlined,
            label: t('pl_edit'),
            onTap: _edit,
          ),
        ],
      ),
    );
  }

  Widget _topText(String text) => Container(
    height: 40,
    alignment: Alignment.center,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w800,
        color: NurungjiColors.dark,
      ),
    ),
  );

  Widget _sheet() => Container(
    key: _sheetKey,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.6,
    ),
    decoration: const BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(NurungjiRadius.sheet),
      ),
      boxShadow: [
        BoxShadow(
          color: Color(0x265D4037),
          blurRadius: 28,
          offset: Offset(0, -6),
        ),
      ],
    ),
    child: SafeArea(
      top: false,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            label: t('sheet_close'),
            onTap: () => Navigator.pop(context),
            child: GestureDetector(
              key: const ValueKey('pl_handle'),
              behavior: HitTestBehavior.opaque,
              onVerticalDragUpdate: (d) => setState(
                () => _drag = (_drag + d.delta.dy).clamp(0, _sheetH),
              ),
              onVerticalDragEnd: _onDragEnd,
              onVerticalDragCancel: () => setState(() => _drag = 0),
              child: Container(
                padding: const EdgeInsets.only(top: 14, bottom: 16),
                alignment: Alignment.center,
                child: Container(
                  width: 44,
                  height: 5,
                  decoration: BoxDecoration(
                    color: NurungjiColors.handle,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
            ),
          ),
          Flexible(
            child: Material(
              type: MaterialType.transparency,
              child: SingleChildScrollView(
                padding: const EdgeInsets.only(bottom: 14),
                child: _panel(),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _panel() {
    const side = EdgeInsets.symmetric(horizontal: 20);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(padding: side, child: _status()),
        const SizedBox(height: 12),
        Container(
          margin: side,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: NurungjiColors.chipBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            children: [for (final m in PlaceMode.values) _modeButton(m)],
          ),
        ),
        const SizedBox(height: 10),
        Padding(
          padding: side,
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _Pick<int>(
                key: const ValueKey('pl_time'),
                label: t('pl_time_label'),
                value: _data.minutes,
                options: {
                  for (final n in kPlaceTimes)
                    n: tf(_to == null ? 'pl_within' : 'pl_detour', {'n': '$n'}),
                },
                onChanged: (v) => _change(() => _data.minutes = v),
                child: (text) => _chip(text, false),
              ),
              _Pick<String?>(
                key: const ValueKey('pl_day'),
                label: t('pl_day_label'),
                value: _day,
                options: {
                  null: t('pl_any_day'),
                  for (final d in _days) d: i18nDay(d),
                },
                onChanged: (v) => _change(() => _day = v),
                child: (text) => _chip(text, _day != null),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          padding: side,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [for (final h in _found.items) _card(h)],
            ),
          ),
        ),
      ],
    );
  }

  // SelectChip 과 같은 모양에 펼침 표시만 더한다
  Widget _chip(String text, bool on) => Container(
    constraints: const BoxConstraints(minHeight: 40),
    padding: const EdgeInsets.fromLTRB(16, 9, 10, 9),
    decoration: ShapeDecoration(
      color: on ? NurungjiColors.yellow : Colors.white,
      shape: StadiumBorder(
        side: BorderSide(
          color: on ? NurungjiColors.yellow : const Color(0x4D8D6E63),
        ),
      ),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          style: TextStyle(
            fontSize: 14,
            fontWeight: on ? FontWeight.w800 : FontWeight.w600,
            color: on ? NurungjiColors.dark : const Color(0xFF5D4037),
          ),
        ),
        const SizedBox(width: 4),
        const Icon(
          Icons.keyboard_arrow_down_rounded,
          size: 18,
          color: NurungjiColors.brown,
        ),
      ],
    ),
  );

  Widget _modeButton(PlaceMode m) {
    final on = m == _data.mode;
    return Expanded(
      flex: m == PlaceMode.transit ? 5 : 4, // 글자가 가장 길다
      child: Semantics(
        button: true,
        selected: on,
        child: BounceTap(
          key: ValueKey('pl_mode_${m.name}'),
          onTap: () => _change(() => _data.mode = m),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Container(
              height: 36,
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                color: NurungjiColors.yellow.withValues(alpha: on ? 1 : 0),
                borderRadius: BorderRadius.circular(999),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  t('pl_m_${m.name}'),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: on ? FontWeight.w800 : FontWeight.w700,
                    color: on ? NurungjiColors.dark : NurungjiColors.chipFg,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _time(PlaceRoute r, double seconds, {int least = 1}) {
    final n = (seconds / 60).round();
    return tf(r.straight ? 'pl_min' : 'pl_exact', {
      'n': '${n < least ? least : n}',
    });
  }

  double get _extra => _route!.seconds - (_direct?.seconds ?? 0);

  Widget _status() {
    final items = _found.items;
    final count = _found.within
        ? tf('pl_found', {'n': '${items.length}'})
        : t(items.isEmpty ? 'pl_none' : 'pl_none_near');
    final (route, chosen) = (_route, _chosen);
    var now = count;
    var sub = items.isEmpty ? '' : t(_to == null ? 'pl_hint_near' : 'pl_hint');
    if (_loading) {
      now = t('pl_loading');
    } else if (route != null) {
      if (chosen == null) {
        now =
            '${tf('pl_direct', {'time': _time(route, route.seconds)})} · $count';
      } else if (_to == null) {
        now = tf('pl_reach', {
          'name': chosen.name,
          'time': _time(route, route.seconds),
        });
      } else {
        now = tf('pl_via', {
          'name': chosen.name,
          'time': _time(route, route.seconds),
          'more': _time(route, _extra),
        });
      }
      if (route.straight) sub = t('pl_straight');
    }
    return Semantics(
      liveRegion: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            now,
            key: const ValueKey('pl_now'),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 19,
              height: 1.3,
              fontWeight: FontWeight.w800,
              color: NurungjiColors.dark,
            ),
          ),
          Text(
            sub,
            style: const TextStyle(fontSize: 13, color: NurungjiColors.brown),
          ),
        ],
      ),
    );
  }

  Widget _card(PlaceHit h) {
    final on = h.id == _chosen?.id;
    final route = _route;
    // 고른 카드는 어림값 대신 실제 시간
    final minutes = on && !_loading && route != null && !route.straight
        ? tf(_to == null ? 'pl_exact' : 'pl_exact_more', {
            'n': '${(_extra / 60).round().clamp(_to == null ? 1 : 0, 9999)}',
          })
        : tf(_to == null ? 'pl_min' : 'pl_min_more', {'n': '${h.minutes}'});
    Text line(String s, double size, FontWeight w, Color c) => Text(
      s,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: size, fontWeight: w, color: c),
    );
    return Container(
      key: on ? _chosenKey : null,
      width: 224,
      margin: const EdgeInsets.only(right: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(NurungjiRadius.input),
        border: Border.all(
          color: on ? NurungjiColors.yellow : NurungjiColors.chipBg,
          width: 2,
        ),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              button: true,
              selected: on,
              child: InkWell(
                key: ValueKey('pl_row_${h.id}'),
                borderRadius: BorderRadius.circular(NurungjiRadius.input),
                onTap: () => _choose(h),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 9, 12, 7),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      line(
                        [
                          minutes,
                          if (h.spot != null) t('tw_kind_pickup'),
                        ].join(' · '),
                        12,
                        FontWeight.w700,
                        NurungjiColors.brown,
                      ),
                      line(h.name, 15, FontWeight.w800, NurungjiColors.dark),
                      line(
                        [
                          shortPlace(h.address),
                          h.when,
                        ].where((s) => s.isNotEmpty).join(' · '),
                        12,
                        FontWeight.w400,
                        NurungjiColors.brown,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
              child: Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      key: ValueKey('pl_see_${h.id}'),
                      style: _soft,
                      onPressed: () => Navigator.pop(context, h),
                      child: Text(t('pl_see')),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: FilledButton(
                      key: ValueKey('pl_route_${h.id}'),
                      // 노랑은 고른 곳에만
                      style: on
                          ? _soft.copyWith(
                              backgroundColor: const WidgetStatePropertyAll(
                                NurungjiColors.yellow,
                              ),
                            )
                          : _soft,
                      onPressed: () => launchUrl(
                        placeRouteUrl(
                          _start.at,
                          h,
                          _data.mode,
                          fromLabel: t('pl_start'),
                          toLabel: t('pl_end'),
                          to: _end?.at,
                        ),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: Text(t('directions_btn')),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

final _soft = FilledButton.styleFrom(
  backgroundColor: NurungjiColors.chipBg,
  foregroundColor: NurungjiColors.dark,
  minimumSize: const Size(0, 44),
  padding: const EdgeInsets.symmetric(horizontal: 12),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(NurungjiRadius.button),
  ),
  textStyle: const TextStyle(
    fontFamily: 'Pretendard',
    fontSize: 13,
    fontWeight: FontWeight.w700,
  ),
);

BoxDecoration _floating(BorderRadius? radius) => BoxDecoration(
  color: const Color(0xFFFFFEFA), // 웹 .tab-bar · MapTopBar 와 같은 종이색
  shape: radius == null ? BoxShape.circle : BoxShape.rectangle,
  borderRadius: radius,
  boxShadow: const [
    BoxShadow(color: Color(0x2E5D4037), blurRadius: 14, offset: Offset(0, 5)),
  ],
);

/// 위쪽 줄의 둥근 버튼(40).
class _TopButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _TopButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: BounceTap(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: _floating(null),
        child: Icon(icon, size: 21, color: NurungjiColors.dark),
      ),
    ),
  );
}

/// 누르면 고를 것이 펼쳐진다(웹 select). 모양은 [child] 가 그린다.
class _Pick<T> extends StatelessWidget {
  final String label; // 화면 읽기용
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final Widget Function(String text) child;
  const _Pick({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.child,
  });

  // PopupMenu 는 null 값을 '취소'로 여겨서 순서 번호로 주고받는다
  @override
  Widget build(BuildContext context) {
    final keys = options.keys.toList();
    return PopupMenuButton<int>(
      tooltip: label,
      initialValue: keys.indexOf(value),
      position: PopupMenuPosition.under,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NurungjiRadius.dialog),
      ),
      onSelected: (i) => onChanged(keys[i]),
      itemBuilder: (_) => [
        for (final (i, k) in keys.indexed)
          PopupMenuItem(
            value: i,
            child: Text(
              options[k]!,
              style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 14,
                fontWeight: k == value ? FontWeight.w800 : FontWeight.w500,
                color: NurungjiColors.dark,
              ),
            ),
          ),
      ],
      child: child(options[value]!),
    );
  }
}
