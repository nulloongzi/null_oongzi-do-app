// places_map_screen.dart — 내 장소에서 찾기: 지도 위에서 출발·도착과 들를 곳을 고른다.
//   · 지도(widgets/places_map.dart): 경로선과 핀(고른 곳만 진하게). 핀이나 카드를 고르면 그곳을 들러 가는 길로 바뀐다
//   · 위쪽 줄: 출발 ⇄ 도착, 장소 고치기. 지도 첫 화면(MapTopBar)과 같은 자리·크기
//   · 아래 시트: 이동수단, 시간·요일, 갈 수 있는 곳 카드. 팀 상세 시트처럼 손잡이를 쓸어내려 닫는다
// 핀과 경로선은 갈색, 강조는 노랑(웹 docs/design-system.md).
//   · 내 일정(places_week_sheet.dart)을 정했으면 시간·요일 칩 대신 운동할 요일 줄이 나오고, 출발지와 시각은 일정이 정한다.
//     요일은 오늘부터 7일이고, 고른 날의 일정을 누르면 그날만 빠진다(휴가·휴강·명절).
//     카드에는 나서는 시각 → 도착 → 운동 → 돌아온 시각을 한 줄로 그린다
//   · 장소 더하기·고치기·지우기는 places_sheet.dart
// 검색 창의 '내 장소에서 찾기'와 도시락 식단표의 추천 칸으로 연다. '팀 보기'를 누르면 그 PlaceHit 을 돌려주며 닫힌다.
// 웹 js/places-ui.js 와 같은 구성, 계산과 저장은 services/my_places.dart. 위치 권한은 쓰지 않는다.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/analytics.dart';
import '../services/i18n.dart';
import '../services/my_places.dart';
import '../services/my_week.dart';
import '../services/place_route.dart';
import '../services/schedule_parse.dart' show scheduleDays;
import '../services/this_week.dart' show shortPlace;
import '../theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/map_detail_panel.dart' show kSheetCloseRatio;
import '../widgets/map_round_button.dart';
import '../widgets/pick_menu.dart';
import '../widgets/place_icon.dart';
import '../widgets/places_map.dart';
import '../widgets/week_day_chip.dart';
import 'places_sheet.dart';
import 'places_week_sheet.dart';

// 자주 쓰는 것만 펼치고 나머지는 더보기(2026-12-23 결정, 웹과 같다)
const _modes = [PlaceMode.transit, PlaceMode.car, PlaceMode.walk];
const _more = [PlaceMode.bike, PlaceMode.pm];

typedef RouteLoader =
    Future<PlaceRoute?> Function(
      LatLng from,
      LatLng to,
      PlaceMode mode, {
      LatLng? via,
    });

/// 도시락 식단표에서 고른 곳을 지도 첫 화면이 열어 달라는 요청(map_screen.dart 가 듣는다).
final ValueNotifier<PlaceHit?> openHitRequest = ValueNotifier(null);

class PlacesMapScreen extends StatefulWidget {
  final MyPlaces data;
  final List<Club> clubs;
  final List<PickupSpot> spots;

  /// 보고 있던 지도 자리. '지도에서 고르기'가 여기서 시작한다.
  final LatLng center;
  final RouteLoader loadRoute;

  /// 먼저 볼 요일(내 일정을 정했을 때).
  final String? day;

  /// 테스트에서 네이버 지도 대신 쓸 것.
  final Widget Function(PlacesScene, ValueChanged<String>)? map;

  const PlacesMapScreen({
    super.key,
    required this.data,
    required this.clubs,
    required this.spots,
    required this.center,
    this.loadRoute = loadPlaceRoute,
    this.day,
    this.map,
  });

  @override
  State<PlacesMapScreen> createState() => _PlacesMapScreenState();
}

class _PlacesMapScreenState extends State<PlacesMapScreen> {
  int _from = 0;
  int? _to; // null = 출발지 주변
  late String? _day = widget.day;
  // fits = 갈 수 있는 곳 수. 일정으로 찾으면 시각을 모르는 곳은 세지 않는다
  DayFound _found = (items: [], fits: 0, within: false);
  Map<String, int> _fits = {}; // 추천할 날마다 갈 수 있는 곳 수
  MyWeek _now = MyWeek(); // 앞으로 7일의 내 일정(그날만 뺀 것은 빠져 있다)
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
  bool get _planned => _data.planned;

  @override
  void initState() {
    super.initState();
    if (_data.list.length > 1) _to = 1;
    if (_data.list.isEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _edit());
    } else {
      _refresh();
      _track();
      _askWeek();
    }
  }

  // 처음 한 번만 묻는다. 그냥 닫으면 지금까지의 화면 그대로 쓴다
  void _askWeek() {
    if (_data.me != null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _editWeek();
    });
  }

  // 계측에는 장소를 담지 않는다
  void _track() => Track.event('places_find', {
    'mode': _data.mode.name,
    'minutes': _data.minutes,
    'on_way': _to == null ? 0 : 1,
    'week': _planned ? 1 : 0,
    'results': _found.within ? _found.fits : 0,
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
    if (_planned) {
      final me = _data.me!, week = placeWeek();
      // 오늘부터 세어 가장 가까운 운동할 날
      _day ??= week.firstWhere(me.playOn).day;
      _now = me.next7();
      final all = {
        for (final w in week)
          if (w.day == _day || me.playOn(w)) w.day: _findOn(w.day),
      };
      _found = all[_day]!;
      _fits = all.map((d, f) => MapEntry(d, f.fits));
    } else {
      final r = findFromPlace(
        widget.clubs,
        widget.spots,
        from: _start.at,
        to: _end?.at,
        mode: _data.mode,
        minutes: _data.minutes,
        day: _day,
      );
      _found = (items: r.items, fits: r.items.length, within: r.within);
    }
    _chosen = _found.items.where((h) => h.id == before).firstOrNull;
    _direct = null;
    _setEnds();
    _showRoute();
  }

  DayFound _findOn(String day) => findForDay(
    widget.clubs,
    widget.spots,
    list: _data.list,
    me: _now,
    day: day,
    mode: _data.mode,
  );

  // 그날을 추천하는지(운동할 요일이거나 일정이 빈 날)
  bool _open(String? day) =>
      placeWeek().any((w) => w.day == day && _data.me!.playOn(w));

  // 일정으로 찾은 곳은 빈 시간마다 출발·도착이 다르다. 도착이 null 이면 출발지로 돌아온다
  (int, int?) _endsOf(PlaceHit h) => switch (h.gap) {
    final g? => (g.from, g.from == g.to ? null : g.to),
    _ => (_from, _to),
  };

  // 위쪽 줄의 출발·도착을 고른 곳(없으면 맨 앞에 놓인 곳)의 빈 시간에 맞춘다
  void _setEnds() {
    if (!_planned) return;
    final gap =
        (_chosen ?? _found.items.firstOrNull)?.gap ??
        placeGaps(_data.list, _now.rows, _day!).lastOrNull;
    if (gap == null) return;
    _from = gap.from;
    _to = gap.from == gap.to ? null : gap.to;
  }

  // 같은 곳을 다시 누르면 들르지 않는 길로 돌아간다
  void _choose(PlaceHit h) {
    _chosen = h.id == _chosen?.id ? null : h;
    _setEnds();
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
    if (_planned) return _showTrip(mine);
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

  // 일정으로 고른 곳: 가는 길과 돌아가는 길을 따로 받아야 도착 시각을 안다.
  // 실제 길이 올 때까지 선은 그리지 않는다. 직선이 먼저 뜨면 잘못 찾은 길로 보인다(2026-12-24)
  Future<void> _showTrip(int mine) async {
    final (a, b, h, mode) = (_start.at, _end?.at, _chosen, _data.mode);
    setState(() {
      _loading = h != null;
      _route = null;
      _draw();
    });
    if (h == null) return; // 고르기 전까지는 길이 없다
    final legs = await Future.wait([
      for (final (x, y) in [(a, h.at), if (b != null) (h.at, b)])
        widget
            .loadRoute(x, y, mode)
            .then((r) => r ?? PlaceRoute.estimate([x, y], mode)),
    ]);
    if (!mounted || mine != _turn) return;
    final (go, back) = (legs.first.seconds / 60, legs.last.seconds / 60);
    setState(() {
      if ((h.trip, h.gap) case (final t?, final g?)) {
        final real = h.withTrip(placeTrip(t.start, t.end, g.leave, go, back));
        _found = (
          items: [for (final x in _found.items) identical(x, h) ? real : x],
          fits: _found.fits,
          within: _found.within,
        );
        _chosen = real;
      }
      _route = PlaceRoute(legs.fold(0, (s, l) => s + l.seconds), [
        for (final l in legs) ...l.segs,
      ], straight: legs.any((l) => l.straight));
      _loading = false;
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
            text: h.late
                ? _spareText(h.trip!)
                : tf(_endsOf(h).$2 == null ? 'pl_pin' : 'pl_pin_more', {
                    'n': '${h.minutes}',
                  }),
            late: h.late,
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

  // ── 내 일정 ──
  Future<void> _editWeek() async {
    final saved = await editPlaceWeek(
      context,
      data: _data,
      clubs: widget.clubs,
      spots: widget.spots,
      center: widget.center,
      saveLabel: 'wk_save',
    );
    if (!mounted) return;
    if (_data.list.isEmpty) {
      Navigator.pop(context); // 새 장소를 담으러 갔다가 다 지웠다
      return;
    }
    if (saved) {
      _chosen = null;
      if (!_planned || !_open(_day)) _day = null;
    }
    // 저장하지 않았어도 장소는 바뀌었을 수 있다
    if (_from >= _data.list.length) _from = 0;
    if (_to case final to? when to >= _data.list.length || to == _from) {
      _to = null;
    }
    _refresh();
    if (saved) _track();
  }

  // ── 장소 더하기·지우기 ──
  Future<void> _edit() async {
    final before = _data.list.length;
    final added = await showAppSheet<bool>(
      context,
      background: Colors.white,
      child: PlacesSheet(data: _data, center: widget.center),
    );
    if (!mounted) return;
    final n = _data.list.length;
    if (n == 0) {
      Navigator.pop(context);
      return;
    }
    if (added == null && n == before) return;
    setState(() {
      // 둘째부터는 새 장소를 도착으로 잡아 가는 길을 바로 보인다
      // 고치기만 했으면(false) 출발과 도착은 그대로 둔다
      if (added != false || n != before) {
        if (added != true || _from >= n) _from = 0;
        _to = n < 2 ? null : (added == true ? n - 1 : 1);
        if (_to == _from) _from = 0;
      }
      _route = null;
    });
    _refresh();
    _track();
    _askWeek();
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
          MapRoundButton(
            key: const ValueKey('pl_close'),
            icon: Icons.arrow_back_ios_new_rounded,
            label: MaterialLocalizations.of(context).backButtonTooltip,
            onTap: () => Navigator.pop(context),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: DecoratedBox(
              decoration: mapFloating(BorderRadius.circular(999)),
              child: Row(
                children: [
                  if (_planned)
                    ..._fixedEnds()
                  else ...[
                    Expanded(
                      child: PickMenu<int>(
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
                      child: PickMenu<int?>(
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
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          MapRoundButton(
            key: const ValueKey('pl_edit'),
            icon: Icons.add_home_outlined,
            label: t('pl_edit'),
            onTap: _edit,
          ),
        ],
      ),
    );
  }

  // 일정이 정한 길은 고르는 칸이 아니라 한 방향으로만 보인다
  List<Widget> _fixedEnds() => [
    Expanded(child: _topText(_start.name)),
    if (_end != null)
      const Icon(
        Icons.arrow_right_alt_rounded,
        size: 24,
        color: NurungjiColors.dark,
      ),
    Expanded(child: _topText(_end?.name ?? t('pl_around'))),
  ];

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
        Padding(
          padding: const EdgeInsets.only(left: 20, right: 12),
          child: Row(
            children: [
              Expanded(child: _planned ? _playDays() : _chips()),
              _weekButton(),
            ],
          ),
        ),
        if (_planned) _busyChips(),
        const SizedBox(height: 10),
        Container(
          margin: side,
          padding: const EdgeInsets.symmetric(horizontal: 4),
          decoration: BoxDecoration(
            color: NurungjiColors.chipBg,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            children: [for (final m in _modes) _modeButton(m), _moreModes()],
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

  Widget _chips() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      PickMenu<int>(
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
      PickMenu<String?>(
        key: const ValueKey('pl_day'),
        label: t('pl_day_label'),
        value: _day,
        options: {
          null: t('pl_any_day'),
          for (final d in scheduleDays) d: i18nDay(d),
        },
        onChanged: (v) => _change(() => _day = v),
        child: (text) => _chip(text, _day != null),
      ),
    ],
  );

  // 오늘부터 7일. 운동할 날에는 갈 수 있는 곳 수를 함께 보인다
  Widget _playDays() => Row(
    children: [
      for (final w in placeWeek())
        Expanded(
          child: WeekDayChip(
            key: ValueKey('pl_day_${w.day}'),
            day: w.day,
            date: w.date,
            on: w.day == _day,
            rest: !_data.me!.playOn(w),
            count: _fits[w.day],
            onTap: () => _change(() => _day = w.day),
          ),
        ),
    ],
  );

  // 고른 날의 내 일정. 누르면 그날만 빠지고, 다시 누르면 돌아온다
  Widget _busyChips() {
    final me = _data.me!, w = placeWeek().firstWhere((w) => w.day == _day);
    final rows = [
      for (final r in me.rows)
        if (r.days.contains(_day)) r,
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [for (final (i, r) in rows.indexed) _busyChip(i, me, r, w)],
      ),
    );
  }

  Widget _busyChip(int i, MyWeek me, WeekRow r, PlaceDay w) {
    final on = me.rowOn(r, w.date), time = '${r.start}~${r.end}';
    final name = r.place >= 0 && r.place < _data.list.length
        ? _data.list[r.place].name
        : '';
    final color = on ? NurungjiColors.dark : NurungjiColors.brown;
    return Semantics(
      button: true,
      excludeSemantics: true,
      label: [
        if (name.isNotEmpty) name,
        time,
        t(on ? 'wk_skip' : 'wk_back'),
      ].join(' '),
      onTap: () => _change(() => me.flip(r, w.date)),
      child: BounceTap(
        key: ValueKey('pl_busy_$i'),
        onTap: () => _change(() => me.flip(r, w.date)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: on ? NurungjiColors.chipBg : null,
            border: Border.all(color: NurungjiColors.chipBg, width: 1.5),
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(placeIcon(name), size: 19, color: color),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  time,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    fontFeatures: const [FontFeature.tabularFigures()],
                    color: color,
                    decoration: on ? null : TextDecoration.lineThrough,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                on ? Icons.close : Icons.replay,
                size: 17,
                color: NurungjiColors.brown,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _weekButton() => IconButton(
    key: const ValueKey('pl_week'),
    tooltip: t('wk_title'),
    icon: const Icon(Icons.calendar_today_outlined, size: 21),
    color: NurungjiColors.dark,
    onPressed: _editWeek,
  );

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

  Widget _modePill(String text, bool on, {bool menu = false}) {
    final color = on ? NurungjiColors.dark : NurungjiColors.chipFg;
    return Padding(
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
          child: Row(
            children: [
              Text(
                text,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: on ? FontWeight.w800 : FontWeight.w700,
                  color: color,
                ),
              ),
              if (menu)
                Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: color),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeButton(PlaceMode m) {
    final on = m == _data.mode;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: BounceTap(
          key: ValueKey('pl_mode_${m.name}'),
          onTap: () => _change(() => _data.mode = m),
          child: _modePill(t('pl_m_${m.name}'), on),
        ),
      ),
    );
  }

  Widget _moreModes() {
    final on = _more.contains(_data.mode);
    return Expanded(
      child: PickMenu<PlaceMode>(
        key: const ValueKey('pl_more'),
        label: t('pl_more_label'),
        value: _data.mode,
        options: {for (final m in _more) m: t('pl_m_${m.name}')},
        onChanged: (m) => _change(() => _data.mode = m),
        child: (text) => _modePill(on ? text : t('pl_more'), on, menu: true),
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
    } else if (_planned) {
      sub = '';
      if (chosen case PlaceHit(gap: final g?, trip: final p?)) {
        now = g.leave == null
            ? tf('pl_go_at', {'time': placeClock(p.leave)})
            : [
                tf('pl_arrive', {'time': placeClock(p.arrive)}),
                if (p.spare != 0) _spareText(p),
              ].join(', ');
      } else {
        final none = items.isEmpty ? 'pl_none' : 'pl_none_day';
        now =
            '${i18nDay(_day!)} · ${_found.within ? tf('pl_found', {'n': '${_found.fits}'}) : t(none)}';
      }
      if (route != null && route.straight) sub = t('pl_straight');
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

  static String _span(int min) {
    final (h, m) = (min ~/ 60, min % 60);
    return [
      if (h > 0) tf('pl_h', {'n': '$h'}),
      if (m > 0 || h == 0) tf('pl_exact', {'n': '$m'}),
    ].join(' ');
  }

  static String _spareText(PlaceTrip p) =>
      tf(p.spare < 0 ? 'pl_late' : 'pl_spare', {'t': _span(p.spare.abs())});

  Widget _card(PlaceHit h) {
    final on = h.id == _chosen?.id;
    final route = _route;
    // 고른 카드는 어림값 대신 실제 시간. 일정으로 찾았으면 시각 줄이 실제로 바뀐다
    final (from, to) = _endsOf(h);
    final minutes =
        on && !_planned && !_loading && route != null && !route.straight
        ? tf(to == null ? 'pl_exact' : 'pl_exact_more', {
            'n': '${(_extra / 60).round().clamp(to == null ? 1 : 0, 9999)}',
          })
        : tf(to == null ? 'pl_min' : 'pl_min_more', {'n': '${h.minutes}'});
    Text line(String s, double size, FontWeight w, Color c) => Text(
      s,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: size, fontWeight: w, color: c),
    );
    return Container(
      key: on ? _chosenKey : null,
      width: h.trip == null ? 224 : 288,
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
                          if (h.trip case final p? when p.spare != 0)
                            _spareText(p),
                          if (h.gap != null && h.trip == null) t('pl_no_time'),
                          if (h.spot != null) t('tw_kind_pickup'),
                        ].join(' · '),
                        12,
                        FontWeight.w700,
                        h.late
                            ? NurungjiColors.urgentInk
                            : NurungjiColors.brown,
                      ),
                      line(h.name, 15, FontWeight.w800, NurungjiColors.dark),
                      if ((h.gap, h.trip) case (final g?, final p?))
                        _TripLine(
                          p,
                          from: _data.list[g.from].name,
                          to: _data.list[g.to].name,
                        )
                      else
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
                          _data.list[from].at,
                          h,
                          _data.mode,
                          fromLabel: t('pl_start'),
                          toLabel: t('pl_end'),
                          to: to == null ? null : _data.list[to].at,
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

/// 하루 한 줄: 나서는 시각 ─ 도착 ┄ 운동 ─ 돌아온 시각(웹 .rt-trip). 시각만 적고 나머지는 그림으로.
class _TripLine extends StatelessWidget {
  final PlaceTrip trip;
  final String from; // 장소 이름
  final String to;
  const _TripLine(this.trip, {required this.from, required this.to});

  static const _style = TextStyle(
    fontSize: 12,
    height: 1.2,
    fontWeight: FontWeight.w700,
    color: NurungjiColors.dark,
    fontFeatures: [FontFeature.tabularFigures()],
  );

  Widget _stop(String name, int at) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(placeIcon(name), size: 16, color: NurungjiColors.dark),
      Text(placeClock(at), style: _style),
    ],
  );

  @override
  Widget build(BuildContext context) => Semantics(
    label: tf('pl_trip', {
      'leave': placeClock(trip.leave),
      'arrive': placeClock(trip.arrive),
      'start': placeClock(trip.start),
      'end': placeClock(trip.end),
      'back': placeClock(trip.back),
    }),
    excludeSemantics: true,
    child: Container(
      height: 40,
      margin: const EdgeInsets.only(top: 2),
      // 글자를 크게 쓰는 폰에서도 한 줄에 다 보이게 줄인다
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: IntrinsicWidth(
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 256),
            child: Row(
              spacing: 4,
              children: [
                _stop(from, trip.leave),
                const Expanded(child: _Dash()),
                if (trip.spare > 0) ...[
                  Text(placeClock(trip.arrive), style: _style),
                  const Expanded(child: _Dash(dotted: true)),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: NurungjiColors.yellow,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${placeClock(trip.start)}~${placeClock(trip.end)}',
                    style: _style.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
                const Expanded(child: _Dash()),
                _stop(to, trip.back),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _Dash extends StatelessWidget {
  final bool dotted;
  const _Dash({this.dotted = false});

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _DashPainter(dotted),
    child: const SizedBox(width: 8, height: 2),
  );
}

class _DashPainter extends CustomPainter {
  final bool dotted;
  const _DashPainter(this.dotted);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = NurungjiColors.dark
      ..strokeWidth = 2;
    final y = size.height / 2;
    if (!dotted) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
      return;
    }
    for (var x = 0.0; x < size.width; x += 4) {
      canvas.drawLine(Offset(x, y), Offset(x + 2, y), paint);
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) => old.dotted != dotted;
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
