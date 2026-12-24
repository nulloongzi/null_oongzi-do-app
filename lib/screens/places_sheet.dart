// places_sheet.dart — 내 장소 정하기 시트(웹 #placesOverlay). places_map_screen.dart 가 연다.
//   찾기 → 목록에서 고르기 → 지도에서 확인하고 이름 붙이기(place_spot_screen.dart). 배달앱 주소 설정과 같은 순서
// 새로 담으면 true, 고치면 false 를 돌려주며 닫힌다. 위치 권한은 쓰지 않는다('현재 위치로 찾기'가 없는 까닭은 웹 docs/places.md).
import 'dart:async';

import 'package:flutter/material.dart';

import '../services/i18n.dart';
import '../services/my_places.dart';
import '../services/my_week.dart';
import '../services/place_search.dart';
import '../theme.dart';
import '../widgets/dialog_buttons.dart';
import '../widgets/form_parts.dart';
import '../widgets/place_icon.dart';
import 'place_spot_screen.dart';

const _nameKeys = ['pl_n_home', 'pl_n_work', 'pl_n_school', 'pl_n_family'];
const _first = ['pl_n_home', 'pl_n_work']; // 비어 있으면 먼저 권하는 이름

class PlacesSheet extends StatefulWidget {
  final MyPlaces data;

  /// '지도에서 고르기'를 시작할 자리.
  final LatLng center;

  /// 고치던 중인 일정 줄. 장소를 지우면 번호를 함께 맞춘다.
  final List<WeekRow> draft;
  final Future<List<PlaceSpot>?> Function(String) search;

  /// 테스트에서 네이버 지도와 주소 찾기 대신 쓸 것.
  final SpotMap? map;
  final Future<String?> Function(LatLng) addressOf;

  const PlacesSheet({
    super.key,
    required this.data,
    required this.center,
    this.draft = const [],
    this.search = searchPlaces,
    this.map,
    this.addressOf = addressAt,
  });

  @override
  State<PlacesSheet> createState() => _PlacesSheetState();
}

class _PlacesSheetState extends State<PlacesSheet> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  Timer? _timer;
  int _turn = 0; // 늦게 온 옛 검색 결과를 버린다
  String _want = ''; // '집 추가'로 고른 이름
  List<PlaceSpot> _hits = [];
  String _say = ''; // 결과가 없을 때의 안내

  MyPlaces get _data => widget.data;
  String get _q => _query.text.trim();

  @override
  void dispose() {
    _timer?.cancel();
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  // ── 찾기 ──
  void _onType(String _) {
    _timer?.cancel();
    if (_q.isEmpty) {
      _turn++;
      setState(() {
        _hits = [];
        _say = '';
      });
      return;
    }
    setState(() {}); // 담아 둔 장소를 걷는다
    _timer = Timer(const Duration(milliseconds: 300), _search);
  }

  Future<void> _search() async {
    _timer?.cancel();
    final (q, mine) = (_q, ++_turn);
    if (q.isEmpty) return;
    if (q.length < 2) {
      setState(() {
        _hits = [];
        _say = t('pl_type_more');
      });
      return;
    }
    if (_hits.isEmpty) setState(() => _say = t('pl_searching'));
    final hits = await widget.search(q);
    if (!mounted || mine != _turn) return;
    setState(() {
      _hits = hits ?? [];
      _say = hits == null
          ? t('pl_find_fail')
          : hits.isEmpty
          ? tf('pl_no_hit', {'q': q})
          : '';
    });
  }

  // ── 지도에서 확인 ──
  Future<void> _confirm(PlaceSpot spot, {MyPlace? editing}) async {
    FocusManager.instance.primaryFocus?.unfocus();
    final used = {
      for (final p in _data.list)
        if (p != editing) p.name,
    };
    final names = [
      for (final k in _nameKeys)
        if (!used.contains(t(k))) t(k),
    ];
    // 집·회사가 비어 있으면 먼저 권하고, 다 있으면 넘겨짚지 않는다
    final guess = names.contains(_want)
        ? _want
        : [t('pl_n_home'), t('pl_n_work')].where(names.contains).firstOrNull ??
              '';
    final place = await Navigator.push<MyPlace>(
      context,
      MaterialPageRoute(
        builder: (_) => PlaceSpotScreen(
          spot: spot,
          names: names,
          name: editing?.name ?? guess,
          addressOf: widget.addressOf,
          map: widget.map,
        ),
      ),
    );
    if (place == null || !mounted) return;
    if (editing == null) {
      _data.list.add(place);
    } else {
      _data.list[_data.list.indexOf(editing)] = place;
    }
    await _save();
    if (mounted) Navigator.pop(context, editing == null);
  }

  Future<void> _save() async {
    if (await _data.save() || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('pl_save_fail'))));
  }

  Future<void> _delete(MyPlace p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dctx) => AlertDialog(
        title: Text(tf('pl_del_q', {'name': p.name})),
        actions: dialogButtons([
          DialogBtn.ghost(
            t('cancel'),
            onPressed: () => Navigator.pop(dctx, false),
          ),
          DialogBtn.danger(
            t('pl_del'),
            onPressed: () => Navigator.pop(dctx, true),
          ),
        ]),
      ),
    );
    if (ok != true || !mounted) return;
    final at = _data.list.indexOf(p);
    setState(() => _data.list.removeAt(at));
    // 내 일정은 장소를 번호로 가리킨다
    dropPlace(_data.me?.rows ?? const [], at);
    dropPlace(widget.draft, at);
    await _save();
  }

  // ── 그리기 ──
  @override
  Widget build(BuildContext context) {
    final full = _data.list.length >= kPlacesMax;
    final typing = _q.isNotEmpty && !full;
    return SizedBox(
      // 결과가 바뀔 때마다 시트가 오르내리지 않게 높이를 정해 둔다
      height: MediaQuery.sizeOf(context).height * 0.86,
      child: FormSheetBody(
        title: t('pl_mine'),
        children: [
          if (!full) ...[_field(), if (_hits.isEmpty) _onMap()],
          if (typing) ...[
            if (_say.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 16),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    _say,
                    style: formNoteStyle.copyWith(fontSize: 14),
                  ),
                ),
              ),
            for (final (i, h) in _hits.indexed) _hit(i, h),
          ] else ...[
            if (!full)
              for (final k in _first)
                if (!_data.list.any((p) => p.name == t(k)))
                  _row(
                    key: ValueKey('pl_add_$k'),
                    icon: placeIcon(t(k)),
                    title: Text(
                      tf('pl_add', {'name': t(k)}),
                      style: _titleStyle,
                    ),
                    onTap: () {
                      setState(() => _want = t(k));
                      _focus.requestFocus();
                    },
                  ),
            for (final (i, p) in _data.list.indexed) _mine(i, p),
            const SizedBox(height: 14),
            Text(t(full ? 'pl_full' : 'pl_private'), style: formNoteStyle),
          ],
        ],
      ),
    );
  }

  Widget _field() => TextField(
    key: const ValueKey('pl_query'),
    controller: _query,
    focusNode: _focus,
    maxLength: 60,
    textInputAction: TextInputAction.search,
    onChanged: _onType,
    onSubmitted: (_) => _search(),
    decoration: InputDecoration(
      hintText: _want.isEmpty
          ? t('pl_find_ph')
          : tf('pl_find_ph_of', {'name': _want}),
      counterText: '',
      prefixIcon: const Icon(Icons.search_rounded, color: NurungjiColors.dark),
      suffixIcon: _query.text.isEmpty
          ? null
          : IconButton(
              tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
              icon: const Icon(Icons.cancel, size: 20),
              color: NurungjiColors.brown,
              onPressed: () {
                _query.clear();
                _onType('');
              },
            ),
    ),
  );

  Widget _onMap() => _row(
    key: const ValueKey('pl_on_map'),
    icon: Icons.map_outlined,
    title: Text(t('pl_on_map'), style: _titleStyle),
    onTap: () => _confirm(PlaceSpot(at: widget.center)),
  );

  Widget _hit(int i, PlaceSpot h) => _row(
    key: ValueKey('pl_hit_$i'),
    icon: Icons.place_outlined,
    title: _marked(h.title, _q),
    lines: [
      if (h.name.isNotEmpty) h.address,
      if (h.road.isNotEmpty && h.jibun.isNotEmpty)
        tf('pl_jibun', {'addr': h.jibun}),
    ],
    onTap: () => _confirm(h),
  );

  Widget _mine(int i, MyPlace p) => _row(
    key: ValueKey('pl_mine_$i'),
    icon: placeIcon(p.name),
    title: Text(p.name, style: _titleStyle),
    lines: [p.addr],
    onTap: () => _confirm(
      PlaceSpot(road: p.addr.isEmpty ? p.name : p.addr, at: p.at),
      editing: p,
    ),
    trailing: TextButton(
      key: ValueKey('pl_del_$i'),
      onPressed: () => _delete(p),
      style: TextButton.styleFrom(foregroundColor: NurungjiColors.brown),
      child: Text(t('pl_del'), semanticsLabel: '${p.name} ${t('pl_del')}'),
    ),
  );

  // 찾은 말에 색을 넣어 맞는 결과를 빨리 고르게 한다
  Widget _marked(String text, String q) {
    final i = text.toLowerCase().indexOf(q.toLowerCase());
    if (i < 0 || i + q.length > text.length) {
      return Text(text, style: _titleStyle);
    }
    return Text.rich(
      TextSpan(
        style: _titleStyle,
        children: [
          TextSpan(text: text.substring(0, i)),
          TextSpan(
            text: text.substring(i, i + q.length),
            style: const TextStyle(color: Color(0xFFA65F00)),
          ),
          TextSpan(text: text.substring(i + q.length)),
        ],
      ),
    );
  }

  Widget _row({
    required Key key,
    required IconData icon,
    required Widget title,
    List<String> lines = const [],
    required VoidCallback onTap,
    Widget? trailing,
  }) => Container(
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: NurungjiColors.chipBg)),
    ),
    child: Row(
      children: [
        Expanded(
          child: InkWell(
            key: key,
            onTap: onTap,
            child: Container(
              constraints: const BoxConstraints(minHeight: 56),
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: NurungjiColors.light,
                    foregroundColor: NurungjiColors.dark,
                    child: Icon(icon, size: 21),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        title,
                        for (final s in lines)
                          if (s.isNotEmpty)
                            Text(
                              s,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: formNoteStyle.copyWith(fontSize: 13),
                            ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

const _titleStyle = TextStyle(
  fontFamily: 'Pretendard',
  fontSize: 15,
  fontWeight: FontWeight.w700,
  color: NurungjiColors.dark,
);
