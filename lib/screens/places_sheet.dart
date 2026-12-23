// places_sheet.dart — 내 장소 더하기·지우기 시트(웹 #placesOverlay). places_map_screen.dart 가 연다.
// 담으면 true 를 돌려주며 닫힌다. 위치 권한은 쓰지 않는다 — 장소는 직접 적거나 지도에서 고른다.
import 'package:flutter/material.dart';

import '../services/data_repository.dart';
import '../services/geocoding_service.dart';
import '../services/i18n.dart';
import '../services/my_places.dart';
import '../theme.dart';
import '../widgets/chip_select.dart';
import '../widgets/dialog_buttons.dart';
import '../widgets/form_parts.dart';

const _nameKeys = ['pl_n_home', 'pl_n_work', 'pl_n_school', 'pl_n_family'];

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

  /// 지도에서 한 곳을 고른다. 취소하면 null.
  final Future<LatLng?> Function(BuildContext) pickOnMap;
  final Future<GeoResult?> Function(String) geocode;

  const PlacesSheet({
    super.key,
    required this.data,
    required this.pickOnMap,
    this.geocode = _geocode,
  });

  @override
  State<PlacesSheet> createState() => _PlacesSheetState();
}

class _PlacesSheetState extends State<PlacesSheet> {
  final _name = TextEditingController();
  final _addr = TextEditingController();
  LatLng? _picked; // 지도에서 고른 좌표. 주소를 다시 쓰면 지운다
  String? _nameError;
  String? _addrError;
  bool _busy = false;

  MyPlaces get _data => widget.data;

  @override
  void dispose() {
    _name.dispose();
    _addr.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (await _data.save() || !mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('pl_save_fail'))));
  }

  // ── 장소 더하기 ──
  Future<void> _pickOnMap() async {
    final before = _addr.text;
    final at = await widget.pickOnMap(context);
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
    _data.list.add(MyPlace(name: name, addr: addr, at: at));
    await _save();
    if (mounted) Navigator.pop(context, true);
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
    setState(() => _data.list.remove(p));
    await _save();
  }

  // ── 그리기 ──
  @override
  Widget build(BuildContext context) => FormSheetBody(
    title: t('pl_mine'),
    children: [
      for (final (i, p) in _data.list.indexed)
        Row(
          children: [
            Text(
              p.name,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: NurungjiColors.dark,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                p.addr,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: formNoteStyle,
              ),
            ),
            TextButton(
              key: ValueKey('pl_del_$i'),
              onPressed: () => _delete(p),
              style: TextButton.styleFrom(
                foregroundColor: NurungjiColors.brown,
              ),
              child: Text(
                t('pl_del'),
                semanticsLabel: '${p.name} ${t('pl_del')}',
              ),
            ),
          ],
        ),
      if (_data.list.isNotEmpty) const SizedBox(height: 14),
      if (_data.list.length < kPlacesMax) ..._form(),
    ],
  );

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
