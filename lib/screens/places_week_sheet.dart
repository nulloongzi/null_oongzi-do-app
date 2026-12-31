// places_week_sheet.dart — 내 일정(웹 #weekOverlay): 일정 줄(장소 + 요일들 + 시작~끝), 운동할 요일, 일정이 비는 날(휴가·명절·방학), 성별.
// 회사·수업·알바처럼 종류를 묻지 않고 같은 줄로 받는다. 줄이 여럿이면 하루에 여러 덩어리도 담긴다.
// 내 장소 지도(places_map_screen.dart)와 도시락(lunchbox_screen.dart)에서 연다.
// 정한 것은 장소와 같이 이 기기에만 둔다. 계산은 services/my_week.dart.
import 'package:flutter/material.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/i18n.dart';
import '../services/my_places.dart';
import '../services/my_week.dart';
import '../services/schedule_parse.dart' show scheduleDays;
import '../theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/chip_select.dart';
import '../widgets/form_parts.dart';
import '../widgets/pick_menu.dart';
import '../widgets/place_icon.dart';
import '../widgets/week_day_chip.dart';
import 'places_sheet.dart';

final _weekdays = scheduleDays.take(5).toList();
const _newPlace = -2;

/// 내 일정을 고친다. 저장했으면 true. 그냥 닫아도 '물어봤다'는 것은 남겨 다시 묻지 않는다.
Future<bool> editPlaceWeek(
  BuildContext context, {
  required MyPlaces data,
  required List<Club> clubs,
  required List<PickupSpot> spots,
  required LatLng center,
  required String saveLabel,
}) async {
  final me = await showAppSheet<MyWeek>(
    context,
    background: Colors.white,
    child: PlacesWeekSheet(
      data: data,
      clubs: clubs,
      spots: spots,
      center: center,
      saveLabel: saveLabel,
    ),
  );
  if (me == null && data.me != null) return false;
  data.me = me ?? MyWeek();
  if (!await data.save() && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(t('pl_save_fail'))));
  }
  return me != null;
}

class PlacesWeekSheet extends StatefulWidget {
  final MyPlaces data;
  final List<Club> clubs;
  final List<PickupSpot> spots;
  final LatLng center; // 새 장소를 지도에서 고를 때 시작할 자리
  final String saveLabel;
  const PlacesWeekSheet({
    super.key,
    required this.data,
    required this.clubs,
    required this.spots,
    required this.center,
    required this.saveLabel,
  });

  @override
  State<PlacesWeekSheet> createState() => _PlacesWeekSheetState();
}

class _PlacesWeekSheetState extends State<PlacesWeekSheet> {
  late final MyWeek _draft = _start();

  // 처음이면 담아 둔 회사·학교로 평일 줄을 채워 둔다
  MyWeek _start() {
    final me = widget.data.me?.copy() ?? MyWeek();
    if (me.rows.isEmpty && me.play.isEmpty) {
      me.rows = [
        for (final (i, p) in widget.data.list.indexed)
          if (const ['회사', 'Work', '학교', 'School'].contains(p.name))
            WeekRow(place: i, days: [..._weekdays]),
      ];
    }
    return me;
  }

  // 그날 갈 수 있는 곳 수: 보고 고르게
  int _count(String day) => findForDay(
    widget.clubs,
    widget.spots,
    list: widget.data.list,
    me: _draft,
    day: day,
    mode: widget.data.mode,
  ).fits;

  void _flip(List<String> days, String d) =>
      setState(() => days.remove(d) ? null : days.add(d));

  Future<void> _addPlace(WeekRow r) async {
    final added = await showAppSheet<bool>(
      context,
      background: Colors.white,
      child: PlacesSheet(
        data: widget.data,
        center: widget.center,
        draft: _draft.rows,
      ),
    );
    if (!mounted) return;
    setState(() {
      if (added == true) r.place = widget.data.list.length - 1;
    });
  }

  void _save() {
    List<String> sorted(List<String> days) => [
      for (final d in scheduleDays)
        if (days.contains(d)) d,
    ];
    Navigator.pop(
      context,
      MyWeek(
        rows: [
          for (final r in _draft.rows)
            if (r.days.isNotEmpty) r..days = sorted(r.days),
        ],
        play: sorted(_draft.play),
        gender: _draft.gender,
        off: _draft.off,
      ),
    );
  }

  Future<void> _pickDate(DaysOff o, {required bool end}) async {
    final today = placeWeek().first.date;
    final now = DateTime.parse(end ? o.to : o.from);
    final got = await showDatePicker(
      context: context,
      initialDate: now.isBefore(today) ? today : now,
      firstDate: today,
      lastDate: DateTime(today.year + 1, today.month, today.day),
    );
    if (got == null || !mounted) return;
    final d = placeDate(got);
    setState(() {
      end ? o.to = d : o.from = d;
      // 거꾸로 되면 하루로
      if (o.from.compareTo(o.to) > 0) end ? o.from = d : o.to = d;
    });
  }

  // ── 그리기 ──
  @override
  Widget build(BuildContext context) => FormSheetBody(
    title: t('wk_title'),
    children: [
      for (final (i, r) in _draft.rows.indexed) _row(i, r),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const ValueKey('wk_add'),
          style: TextButton.styleFrom(
            foregroundColor: NurungjiColors.dark,
            padding: EdgeInsets.zero,
            alignment: Alignment.centerLeft,
            textStyle: _headStyle,
          ),
          onPressed: () => setState(() => _draft.rows.add(WeekRow())),
          child: Text(t('wk_add')),
        ),
      ),
      const SizedBox(height: 6),
      Text(t('wk_play'), style: _headStyle),
      const SizedBox(height: 10),
      Row(
        children: [
          for (final d in scheduleDays)
            Expanded(
              child: WeekDayChip(
                key: ValueKey('wk_play_$d'),
                day: d,
                on: _draft.play.contains(d),
                count: _count(d),
                onTap: () => _flip(_draft.play, d),
              ),
            ),
        ],
      ),
      const SizedBox(height: 4),
      Row(
        children: [
          Expanded(child: Text(t('wk_off'), style: _headStyle)),
          IconButton(
            key: const ValueKey('wk_off_add'),
            tooltip: t('wk_off_add'),
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add, size: 22),
            color: NurungjiColors.dark,
            onPressed: () => setState(() {
              final today = placeDate(DateTime.now());
              _draft.off.add(DaysOff(today, today));
            }),
          ),
        ],
      ),
      for (final (i, o) in _draft.off.indexed) _off(i, o),
      const SizedBox(height: 6),
      Row(
        children: [
          Expanded(child: Text(t('wk_gender'), style: _headStyle)),
          for (final g in const ['f', 'm'])
            Padding(
              padding: const EdgeInsets.only(left: 8),
              child: SelectChip(
                key: ValueKey('wk_$g'),
                label: t('wk_$g'),
                selected: _draft.gender == g,
                // 다시 누르면 안 고른 것으로
                onSelected: (on) => setState(() => _draft.gender = on ? g : ''),
              ),
            ),
        ],
      ),
      const SizedBox(height: 14),
      ElevatedButton(
        key: const ValueKey('wk_save'),
        style: formSubmitStyle,
        onPressed: _save,
        child: Text(t(widget.saveLabel)),
      ),
      const SizedBox(height: 10),
      Text(
        t('wk_private'),
        textAlign: TextAlign.center,
        style: formNoteStyle.copyWith(fontSize: 13),
      ),
    ],
  );

  Widget _off(int i, DaysOff o) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Row(
      children: [
        _date('wk_start', i, o, end: false),
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 8),
          child: Text('~', style: _timeStyle),
        ),
        _date('wk_end', i, o, end: true),
        IconButton(
          key: ValueKey('wk_off_del_$i'),
          tooltip: t('wk_off_del'),
          visualDensity: VisualDensity.compact,
          icon: const Icon(Icons.close, size: 20),
          color: NurungjiColors.brown,
          onPressed: () => setState(() => _draft.off.removeAt(i)),
        ),
      ],
    ),
  );

  Widget _date(String label, int i, DaysOff o, {required bool end}) {
    final d = DateTime.parse(end ? o.to : o.from);
    final text =
        '${d.month}/${d.day} (${i18nDay(scheduleDays[d.weekday - 1])})';
    return Expanded(
      child: Semantics(
        button: true,
        excludeSemantics: true,
        label: '${t(label)} $text',
        onTap: () => _pickDate(o, end: end),
        child: BounceTap(
          key: ValueKey('wk_off_${end ? 'to' : 'from'}_$i'),
          onTap: () => _pickDate(o, end: end),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            decoration: BoxDecoration(
              color: NurungjiColors.chipBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(text, style: _timeStyle),
            ),
          ),
        ),
      ),
    );
  }

  Widget _row(int i, WeekRow r) {
    final list = widget.data.list;
    final place = r.place >= 0 && r.place < list.length ? list[r.place] : null;
    final all = _weekdays.every(r.days.contains);
    return Container(
      padding: const EdgeInsets.only(bottom: 12),
      margin: const EdgeInsets.only(bottom: 10),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: NurungjiColors.chipBg)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: NurungjiColors.light,
                foregroundColor: NurungjiColors.dark,
                child: Icon(placeIcon(place?.name ?? ''), size: 21),
              ),
              Expanded(
                flex: 2,
                child: PickMenu<int>(
                  key: ValueKey('wk_place_$i'),
                  label: t('pl_name_label'),
                  value: place == null ? -1 : r.place,
                  options: {
                    for (final (n, p) in list.indexed) n: p.name,
                    -1: t('wk_no_place'),
                    if (list.length < kPlacesMax) _newPlace: t('wk_new_place'),
                  },
                  onChanged: (v) => v == _newPlace
                      ? _addPlace(r)
                      : setState(() => r.place = v),
                  child: (text) => _cell(text, bold: true),
                ),
              ),
              Expanded(
                flex: 3,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Row(
                    children: [
                      _time('wk_start', i, r.start, (v) => r.start = v),
                      const Text('~', style: _timeStyle),
                      _time('wk_end', i, r.end, (v) => r.end = v),
                    ],
                  ),
                ),
              ),
              IconButton(
                key: ValueKey('wk_del_$i'),
                tooltip: t('wk_del'),
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 20),
                color: NurungjiColors.brown,
                onPressed: () => setState(() => _draft.rows.removeAt(i)),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Expanded(
                flex: 135,
                child: WeekDayChip(
                  key: ValueKey('wk_weekdays_$i'),
                  day: '',
                  label: t('wk_weekdays'),
                  on: all,
                  onTap: () => setState(() {
                    r.days.removeWhere(_weekdays.contains);
                    if (!all) r.days.addAll(_weekdays);
                  }),
                ),
              ),
              for (final d in scheduleDays)
                Expanded(
                  flex: 100,
                  child: WeekDayChip(
                    key: ValueKey('wk_day_${i}_$d'),
                    day: d,
                    on: r.days.contains(d),
                    onTap: () => _flip(r.days, d),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _time(String label, int i, String now, ValueChanged<String> set) {
    final times = {
      for (var m = 0; m < 1440; m += 30) placeClock(m),
      now,
    }.toList()..sort();
    return PickMenu<String>(
      key: ValueKey('${label}_$i'),
      label: t(label),
      value: now,
      options: {for (final x in times) x: x},
      onChanged: (v) => setState(() => set(v)),
      child: _cell,
    );
  }

  Widget _cell(String text, {bool bold = false}) => Container(
    height: 44,
    alignment: bold ? Alignment.centerLeft : Alignment.center,
    padding: EdgeInsets.symmetric(horizontal: bold ? 10 : 5),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: bold
          ? _timeStyle.copyWith(fontWeight: FontWeight.w800)
          : _timeStyle,
    ),
  );
}

const _headStyle = TextStyle(
  fontFamily: 'Pretendard',
  fontSize: 15,
  fontWeight: FontWeight.w800,
  color: NurungjiColors.dark,
);
const _timeStyle = TextStyle(
  fontFamily: 'Pretendard',
  fontSize: 16,
  fontWeight: FontWeight.w700,
  color: NurungjiColors.dark,
  fontFeatures: [FontFeature.tabularFigures()],
);
