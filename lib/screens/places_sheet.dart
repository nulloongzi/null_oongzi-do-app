// places_sheet.dart — 내 장소 시트: 장소 고르기·더하기, 이동수단·시간·요일, 갈 수 있는 팀과 픽업.
// 검색 창의 '내 장소에서 찾기'로 연다. 웹 js/places-ui.js 와 같은 구성, 계산과 저장은 services/my_places.dart.
// 위치 권한은 쓰지 않는다 — 장소는 직접 적거나 지도에서 고른다.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/analytics.dart';
import '../services/data_repository.dart';
import '../services/geocoding_service.dart';
import '../services/i18n.dart';
import '../services/my_places.dart';
import '../services/this_week.dart' show shortPlace;
import '../theme.dart';
import '../widgets/chip_select.dart';
import '../widgets/dialog_buttons.dart';
import '../widgets/form_parts.dart';

const _nameKeys = ['pl_n_home', 'pl_n_work', 'pl_n_school', 'pl_n_family'];
const _days = ['월', '화', '수', '목', '금', '토', '일'];

/// 주소·역 이름 → 좌표. 주소 함수는 로그인이 필요해 익명으로라도 확보한다.
Future<GeoResult?> _geocode(String query) async {
  try {
    await DataRepository().ensureUid();
  } catch (e) {
    debugPrint('places anon: $e');
    return null;
  }
  return GeocodingService.geocode(query);
}

class PlacesSheet extends StatefulWidget {
  final MyPlaces data;
  final List<Club> clubs;
  final List<PickupSpot> spots;
  final void Function(PlaceHit) onOpen;

  /// 지도에서 한 곳을 고른다. 취소하면 null.
  final Future<LatLng?> Function() pickOnMap;
  final Future<GeoResult?> Function(String) geocode;

  const PlacesSheet({
    super.key,
    required this.data,
    required this.clubs,
    required this.spots,
    required this.onOpen,
    required this.pickOnMap,
    this.geocode = _geocode,
  });

  @override
  State<PlacesSheet> createState() => _PlacesSheetState();
}

class _PlacesSheetState extends State<PlacesSheet> {
  final _name = TextEditingController();
  final _addr = TextEditingController();
  late bool _adding = _data.list.isEmpty;
  int _from = 0;
  int? _to; // 가는 길의 도착 장소. null = 이 장소 주변
  String? _day;
  LatLng? _picked; // 지도에서 고른 좌표. 주소를 다시 쓰면 지운다
  String? _nameError;
  String? _addrError;
  bool _busy = false;

  MyPlaces get _data => widget.data;
  MyPlace get _place => _data.list[_from];

  @override
  void initState() {
    super.initState();
    _track();
  }

  @override
  void dispose() {
    _name.dispose();
    _addr.dispose();
    super.dispose();
  }

  ({List<PlaceHit> items, bool within}) _find() => findFromPlace(
    widget.clubs,
    widget.spots,
    from: _place.at,
    to: _to == null ? null : _data.list[_to!].at,
    mode: _data.mode,
    minutes: _data.minutes,
    day: _day,
  );

  // 계측에는 장소를 담지 않는다
  void _track() {
    if (_data.list.isEmpty) return;
    final r = _find();
    Track.event('places_find', {
      'mode': _data.mode.name,
      'minutes': _data.minutes,
      'on_way': _to == null ? 0 : 1,
      'results': r.within ? r.items.length : 0,
    });
  }

  Future<void> _save() async {
    if (await _data.save() || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('pl_save_fail'))));
  }

  // 조건이 바뀔 때마다 기억하고 다시 찾는다
  void _change(VoidCallback f) {
    setState(f);
    _save();
    _track();
  }

  // ── 장소 더하기 ──
  Future<void> _pickOnMap() async {
    final before = _addr.text;
    final at = await widget.pickOnMap();
    if (at == null || !mounted) return;
    setState(() {
      _picked = at;
      _addrError = null;
    });
    String? addr;
    try {
      await DataRepository().ensureUid();
      addr = await GeocodingService.reverseGeocode(at.lat, at.lng);
    } catch (e) {
      debugPrint('places reverse: $e');
    }
    // 그 사이 직접 고쳐 썼으면 두고, 주소를 모르면 예전 글이 새 자리를 가리키지 않게 바꾼다
    if (mounted && _addr.text == before) _addr.text = addr ?? t('f_map_loc');
  }

  Future<void> _submit() async {
    final name = _name.text.trim();
    var addr = _addr.text.trim();
    var at = _picked;
    if (addr.isEmpty && at != null) addr = t('f_map_loc');
    setState(() {
      _nameError = name.isEmpty ? t('pl_err_name') : null;
      _addrError = addr.isEmpty ? t('pl_err_addr') : null;
    });
    if (_nameError != null || _addrError != null) return;
    if (at == null) {
      setState(() => _busy = true);
      final r = await widget.geocode(addr);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (r == null) _addrError = t('pl_err_find');
      });
      if (r == null) return;
      at = (lat: r.lat, lng: r.lng);
      final found = [
        r.placeName,
        r.roadAddress,
      ].nonNulls.where((s) => s.isNotEmpty).join(' · ');
      if (found.isNotEmpty) addr = found;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    _change(() {
      _data.list.add(MyPlace(name: name, addr: addr, at: at!));
      _from = _data.list.length - 1;
      _to = null;
      _adding = false;
      _picked = null;
      _name.clear();
      _addr.clear();
    });
  }

  Future<void> _delete() async {
    final p = _place;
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
    setState(() {
      _data.list.remove(p);
      _from = 0;
      _to = null;
      _adding = _data.list.isEmpty;
    });
    await _save();
  }

  // ── 그리기 ──
  @override
  Widget build(BuildContext context) {
    final list = _data.list;
    return FormSheetBody(
      title: t('pl_title'),
      children: [
        if (list.isNotEmpty) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final (i, p) in list.indexed)
                SelectChip(
                  key: ValueKey('pl_place_$i'),
                  label: p.name,
                  selected: !_adding && i == _from,
                  onSelected: (_) => setState(() {
                    _adding = false;
                    _from = i;
                    if (_to == i) _to = null;
                  }),
                ),
              if (list.length < kPlacesMax)
                SelectChip(
                  key: const ValueKey('pl_add'),
                  label: t('pl_add'),
                  selected: _adding,
                  onSelected: (_) => setState(() => _adding = !_adding),
                ),
            ],
          ),
          const SizedBox(height: 14),
        ],
        ...(_adding ? _form() : _results()),
      ],
    );
  }

  List<Widget> _form() => [
    Text(t('pl_private'), style: formNoteStyle),
    const SizedBox(height: 12),
    FormGroup(
      t('pl_name_label'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final k in _nameKeys)
                SelectChip(
                  label: t(k),
                  dense: true,
                  selected: _name.text == t(k),
                  onSelected: (_) => setState(() {
                    _name.text = t(k);
                    _nameError = null;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 8),
          TextField(
            key: const ValueKey('pl_name'),
            controller: _name,
            maxLength: 20,
            textInputAction: TextInputAction.next,
            onChanged: (_) => setState(() => _nameError = null),
            decoration: InputDecoration(
              hintText: t('pl_name_ph'),
              errorText: _nameError,
              counterText: '',
            ),
          ),
        ],
      ),
      invalid: _nameError != null,
    ),
    FormGroup(
      t('pl_addr_label'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('pl_addr'),
            controller: _addr,
            onChanged: (_) => setState(() {
              _picked = null;
              _addrError = null;
            }),
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              hintText: t('pl_addr_ph'),
              errorText: _addrError,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _pickOnMap,
            style: _softButton,
            child: Text(t('f_addr_map')),
          ),
        ],
      ),
      invalid: _addrError != null,
    ),
    ElevatedButton(
      key: const ValueKey('pl_save'),
      onPressed: _busy ? null : _submit,
      style: formSubmitStyle,
      child: _busy ? const FormSubmitSpinner() : Text(t('pl_save')),
    ),
  ];

  List<Widget> _results() {
    final r = _find();
    return [
      Row(
        children: [
          Expanded(child: Text(_place.addr, style: formNoteStyle)),
          TextButton(
            onPressed: _delete,
            style: TextButton.styleFrom(foregroundColor: NurungjiColors.brown),
            child: Text(t('pl_del')),
          ),
        ],
      ),
      const SizedBox(height: 4),
      Wrap(
        spacing: 6,
        runSpacing: 8,
        children: [
          for (final m in PlaceMode.values)
            SelectChip(
              key: ValueKey('pl_mode_${m.name}'),
              label: '${m.icon} ${t('pl_m_${m.name}')}',
              dense: true,
              selected: m == _data.mode,
              onSelected: (_) => _change(() => _data.mode = m),
            ),
        ],
      ),
      const SizedBox(height: 10),
      if (_data.list.length > 1) ...[
        _Select<int?>(
          key: const ValueKey('pl_to'),
          label: t('pl_to_label'),
          value: _to,
          options: {
            null: t('pl_around'),
            for (final (i, p) in _data.list.indexed)
              if (i != _from) i: tf('pl_on_way', {'name': p.name}),
          },
          onChanged: (v) => _change(() => _to = v),
        ),
        const SizedBox(height: 8),
      ],
      Row(
        children: [
          Expanded(
            child: _Select<int>(
              key: const ValueKey('pl_time'),
              label: t('pl_time_label'),
              value: _data.minutes,
              options: {
                for (final n in kPlaceTimes)
                  n: tf(_to == null ? 'pl_within' : 'pl_detour', {'n': '$n'}),
              },
              onChanged: (v) => _change(() => _data.minutes = v),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _Select<String?>(
              key: const ValueKey('pl_day'),
              label: t('pl_day_label'),
              value: _day,
              options: {
                null: t('pl_any_day'),
                for (final d in _days) d: i18nDay(d),
              },
              onChanged: (v) => _change(() => _day = v),
            ),
          ),
        ],
      ),
      const SizedBox(height: 14),
      Semantics(
        liveRegion: true,
        child: Text(
          r.within
              ? tf('pl_found', {'n': '${r.items.length}'})
              : t(r.items.isEmpty ? 'pl_none' : 'pl_none_near'),
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w800,
            color: NurungjiColors.dark,
          ),
        ),
      ),
      const SizedBox(height: 8),
      for (final h in r.items) _row(h),
      Text(t('pl_note'), style: formNoteStyle),
    ];
  }

  Widget _row(PlaceHit h) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    decoration: BoxDecoration(
      color: Colors.white,
      border: Border.all(color: NurungjiColors.chipBg),
      borderRadius: BorderRadius.circular(NurungjiRadius.input),
    ),
    child: Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('pl_row_${h.id}'),
        borderRadius: BorderRadius.circular(NurungjiRadius.input),
        onTap: () => widget.onOpen(h),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: tf(_to == null ? 'pl_min' : 'pl_min_more', {
                          'n': '${h.minutes}',
                        }),
                        children: [
                          if (h.spot != null)
                            TextSpan(
                              text: ' · ${t('tw_kind_pickup')}',
                              style: const TextStyle(
                                color: NurungjiColors.brown,
                              ),
                            ),
                        ],
                      ),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: NurungjiColors.urgentInk,
                      ),
                    ),
                    Text(
                      h.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: NurungjiColors.dark,
                      ),
                    ),
                    Text(
                      [
                        shortPlace(h.address),
                        h.when,
                      ].where((s) => s.isNotEmpty).join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: NurungjiColors.brown,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                key: ValueKey('pl_route_${h.id}'),
                onPressed: () => launchUrl(
                  placeRouteUrl(
                    _place.at,
                    h,
                    _data.mode,
                    fromLabel: t('pl_start'),
                  ),
                  mode: LaunchMode.externalApplication,
                ),
                style: _softButton.copyWith(
                  backgroundColor: const WidgetStatePropertyAll(
                    NurungjiColors.yellow,
                  ),
                ),
                child: Text(t('pl_route')),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

final _softButton = FilledButton.styleFrom(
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

/// 고르기 칸 하나(웹 select 와 같은 자리).
class _Select<T> extends StatelessWidget {
  final String label; // 화면 읽기용
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  const _Select({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: NurungjiColors.chipBg),
        borderRadius: BorderRadius.circular(NurungjiRadius.input),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          style: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: NurungjiColors.dark,
          ),
          items: [
            for (final o in options.entries)
              DropdownMenuItem(
                value: o.key,
                child: Text(
                  o.value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (v) => onChanged(v as T),
        ),
      ),
    ),
  );
}
