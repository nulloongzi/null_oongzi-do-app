// my_week.dart — 내 일정: 언제 어디에 있고 무슨 요일에 운동하고 싶은지. 그걸로 하루에 갈 수 있는 팀을 찾는다.
// 넣는 화면은 screens/places_week_sheet.dart, 보는 화면은 places_map_screen.dart 와 도시락 식단표(diet_grid.dart).
// 웹 js/places.js 의 '내 일정'·'식단표' 부분과 같은 식이라 함께 고친다(같은 표로 두 쪽을 검사한다). 근거는 웹 docs/places.md.
//
// 일정과 성별은 my_places.dart 가 장소와 함께 이 기기에만 저장한다. 서버·계측·밥친구 사본 어디에도 넣지 않는다.
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mergeSort;

import '../models/club.dart';
import '../models/pickup_spot.dart';
import 'my_places.dart';
import 'schedule_parse.dart';
import 'this_week.dart' show clubEvents, spotEvents;

const _latePart =
    1 / 3; // 운동 시간의 이만큼까지 늦는 곳은 '늦음'으로 밝히고 남긴다(2026-12-24 Sungwon)
// 한도(분): 가는 길에 더 걸리는 시간, 집에서 다녀올 때 가는 시간. 전국이 나오지 않게
const _farMin = 90, _farHome = 120;
const _homeNames = ['집', 'Home', '본가', 'Family home'];

/// 일정 한 줄: 장소 + 요일들 + 시작~끝. [end] 가 [start] 보다 이르면 다음 날 끝난다.
class WeekRow {
  int place; // 장소 번호. 없으면 -1(시간만 막는다)
  List<String> days;
  String start; // 'HH:mm'
  String end;
  // 그날만 빼거나, 모두 비는 날인데도 넣은 날짜들('2027-01-01')
  List<String> off, on;
  WeekRow({
    this.place = -1,
    List<String>? days,
    this.start = '09:00',
    this.end = '17:00',
    List<String>? off,
    List<String>? on,
  }) : days = days ?? [],
       off = off ?? [],
       on = on ?? [];

  WeekRow copy({List<String>? days}) => WeekRow(
    place: place,
    days: days ?? [...this.days],
    start: start,
    end: end,
    off: [...off],
    on: [...on],
  );

  static final _time = RegExp(r'^([01]\d|2[0-3]):[0-5]\d$');

  static WeekRow? fromJson(Object? j) {
    if (j is! Map) return null;
    final (place, start, end) = (j['place'], j['start'], j['end']);
    if (start is! String || end is! String) return null;
    if (!_time.hasMatch(start) || !_time.hasMatch(end)) return null;
    return WeekRow(
      place: place is int ? place : -1,
      days: _days(j['days']),
      start: start,
      end: end,
      off: _datesLeft(j['off']),
      on: _datesLeft(j['on']),
    );
  }

  Map<String, Object> toJson() => {
    'place': place,
    'days': days,
    'start': start,
    'end': end,
    'off': off,
    'on': on,
  };
}

List<String> _days(Object? list) => [
  for (final d in scheduleDays)
    if (list is List && list.contains(d)) d,
];

final _date = RegExp(r'^\d{4}-\d\d-\d\d$');

// 지난 날짜는 읽을 때 버린다
bool _left(Object? d) =>
    d is String &&
    _date.hasMatch(d) &&
    d.compareTo(placeDate(DateTime.now())) >= 0;
List<String> _datesLeft(Object? list) => [
  if (list is List)
    for (final d in list)
      if (_left(d)) d as String,
];

String placeDate(DateTime d) {
  String two(int n) => '$n'.padLeft(2, '0');
  return '${d.year}-${two(d.month)}-${two(d.day)}';
}

typedef PlaceDay = ({String day, DateTime date});

/// 오늘부터 7일.
List<PlaceDay> placeWeek([DateTime? now]) {
  final t = now ?? DateTime.now();
  return [
    for (var i = 0; i < 7; i++)
      if (DateTime(t.year, t.month, t.day + i) case final d)
        (day: scheduleDays[d.weekday - 1], date: d),
  ];
}

/// 일정이 모두 비는 날들(휴가·명절·방학). 끝날도 들어간다.
class DaysOff {
  String from; // '2027-02-05'
  String to;
  DaysOff(this.from, this.to);

  static DaysOff? fromJson(Object? j) {
    if (j is! Map) return null;
    final (from, to) = (j['from'], j['to']);
    if (from is! String || !_date.hasMatch(from) || !_left(to)) return null;
    return from.compareTo(to as String) > 0 ? null : DaysOff(from, to);
  }

  Map<String, Object> toJson() => {'from': from, 'to': to};

  bool has(String date) => from.compareTo(date) <= 0 && date.compareTo(to) <= 0;
}

class MyWeek {
  List<WeekRow> rows;
  List<String> play; // 운동할 요일
  String gender; // '' · 'f' · 'm'
  List<DaysOff> off; // 일정이 모두 비는 날들
  MyWeek({
    List<WeekRow>? rows,
    List<String>? play,
    this.gender = '',
    List<DaysOff>? off,
  }) : rows = rows ?? [],
       play = play ?? [],
       off = off ?? [];

  // ── 그날만 다른 일정(휴가·휴강·명절) ──
  bool rowOn(WeekRow r, DateTime date) {
    final d = placeDate(date);
    return !r.off.contains(d) &&
        (!off.any((o) => o.has(d)) || r.on.contains(d));
  }

  /// 그날만 빼거나 다시 넣는다.
  void flip(WeekRow r, DateTime date) {
    final d = placeDate(date), on = !rowOn(r, date);
    r.off.remove(d);
    r.on.remove(d);
    if (rowOn(r, date) != on) (on ? r.on : r.off).add(d);
  }

  /// 앞으로 7일의 내 일정: 비는 날을 요일에서 뺀 사본. 아래 계산은 요일만 보면 된다.
  MyWeek next7([DateTime? now]) {
    final week = placeWeek(now);
    return MyWeek(
      rows: [
        for (final r in rows)
          r.copy(
            days: [
              for (final w in week)
                if (r.days.contains(w.day) && rowOn(r, w.date)) w.day,
            ],
          ),
      ],
      play: play,
      gender: gender,
      off: off,
    );
  }

  /// 추천할 날: 운동할 요일이거나, 있던 일정이 비어 시간이 난 날.
  bool playOn(PlaceDay w) =>
      play.contains(w.day) ||
      rows.any((r) => r.days.contains(w.day) && !rowOn(r, w.date));

  static MyWeek? fromJson(Object? j) {
    if (j is! Map) return null;
    final (rows, gender, off) = (j['rows'], j['gender'], j['off']);
    return MyWeek(
      rows: (rows is List ? rows : const [])
          .map(WeekRow.fromJson)
          .nonNulls
          .toList(),
      play: _days(j['play']),
      gender: gender == 'f' || gender == 'm' ? gender as String : '',
      off: (off is List ? off : const [])
          .map(DaysOff.fromJson)
          .nonNulls
          .toList(),
    );
  }

  Map<String, Object> toJson() => {
    'rows': rows,
    'play': play,
    'gender': gender,
    'off': off,
  };

  MyWeek copy() => MyWeek(
    rows: [for (final r in rows) r.copy()],
    play: [...play],
    gender: gender,
    off: [for (final o in off) DaysOff(o.from, o.to)],
  );
}

/// [rows] 가 가리키는 장소 번호를 [at] 번 장소를 지운 뒤에 맞춘다.
void dropPlace(List<WeekRow> rows, int at) {
  for (final r in rows) {
    if (r.place == at) {
      r.place = -1;
    } else if (r.place > at) {
      r.place--;
    }
  }
}

/// 빈 시간. 출발지는 바로 앞 일정의 장소, 돌아갈 곳은 바로 뒤 일정의 장소, 없으면 집.
/// [leave]·[until] 은 분, 앞뒤에 일정이 없으면 null.
typedef PlaceGap = ({int from, int to, int? leave, int? until});

/// 한 번 다녀오는 시각들(분). [spare] = 시작까지 남는 분(음수면 늦음).
typedef PlaceTrip = ({
  int leave,
  int arrive,
  int start,
  int end,
  int spare,
  int back,
});

int _clock(String t) =>
    int.parse(t.substring(0, 2)) * 60 + int.parse(t.substring(3));

String placeClock(int min) {
  final m = min % 1440;
  String two(int n) => '$n'.padLeft(2, '0');
  return '${two(m ~/ 60)}:${two(m % 60)}';
}

String _dayBefore(String day) =>
    scheduleDays[(scheduleDays.indexOf(day) + 6) % 7];

/// 집: 이름으로 찾고, 없으면 일정에 안 쓴 첫 장소. 장소가 없으면 -1.
int placeHome(List<MyPlace> list, List<WeekRow> rows) {
  var home = list.indexWhere((p) => _homeNames.contains(p.name));
  if (home == -1) {
    home = list.indexed
        .where((p) => !rows.any((r) => r.place == p.$1))
        .map((p) => p.$1)
        .followedBy([-1])
        .first;
  }
  return home == -1 && list.isNotEmpty ? 0 : home;
}

/// 그날 막혀 있는 내 일정(분). 자정을 넘긴 일정은 다음 날로 나눈다.
List<({int start, int end, WeekRow row})> placeBusy(
  List<WeekRow> rows,
  String day,
) {
  final before = _dayBefore(day);
  return [
    for (final r in rows) ...[
      if (r.days.contains(day))
        (
          start: _clock(r.start),
          end: _clock(r.end) > _clock(r.start) ? _clock(r.end) : 1440,
          row: r,
        ),
      if (_clock(r.end) > 0 &&
          _clock(r.end) <= _clock(r.start) &&
          r.days.contains(before))
        (start: 0, end: _clock(r.end), row: r),
    ],
  ];
}

/// 그날의 빈 시간들.
List<PlaceGap> placeGaps(List<MyPlace> list, List<WeekRow> rows, String day) {
  final home = placeHome(list, rows);
  final blocks = placeBusy(rows, day)
    ..sort((a, b) {
      final byStart = a.start.compareTo(b.start);
      return byStart != 0 ? byStart : a.end.compareTo(b.end);
    });
  final gaps = <PlaceGap>[];
  var from = home;
  int? leave;
  for (final b in blocks) {
    final place = b.row.place >= 0 && b.row.place < list.length
        ? b.row.place
        : -1;
    if (b.start > (leave ?? 0)) {
      gaps.add((
        from: from,
        to: place == -1 ? home : place,
        leave: leave,
        until: b.start,
      ));
    }
    if (leave == null || b.end >= leave) {
      if (place != -1) from = place;
      leave = b.end;
    }
  }
  if (leave == null || leave < 1440) {
    gaps.add((from: from, to: home, leave: leave, until: null));
  }
  return gaps;
}

/// [go]·[back] = 가는·돌아오는 분. 어림이라 5분 단위로, 늦는 쪽으로 맞춘다.
/// [leave] 가 null 이면(앞 일정 없음) 시작에 맞춰 나갈 시각을 거꾸로 센다.
PlaceTrip placeTrip(int start, int end, int? leave, double go, double back) {
  final arrive = leave == null ? start : ((leave + go) / 5).ceil() * 5;
  return (
    leave: leave ?? ((start - go) / 5).floor() * 5,
    arrive: arrive,
    start: start,
    end: end,
    spare: start - arrive,
    back: ((end + back) / 5).ceil() * 5,
  );
}

// 내가 못 가는 성별 전용 팀. 팀이 '대상'에 전용이라고 적은 것만 본다(이름으로 넘겨짚지 않는다)
bool _shut(Club c, String gender) {
  final only = switch (gender) {
    'm' => '여성전용',
    'f' => '남성전용',
    _ => null,
  };
  return only != null &&
      (c.target ?? '').replaceAll(RegExp(r'\s'), '').contains(only);
}

/// 하루 찾기의 답. items 는 제시간 → 늦음 → 시각을 모르는 곳, 그 안에서는 덜 돌아가는 순.
/// fits = 갈 수 있는 곳 수(시각 모름 빼고). 없으면 within=false 와 함께 아쉽게 안 맞는 가장 가까운 3곳.
typedef DayFound = ({List<PlaceHit> items, int fits, bool within});

DayFound findForDay(
  List<Club> clubs,
  List<PickupSpot> spots, {
  required List<MyPlace> list,
  required MyWeek me,
  required String day,
  required PlaceMode mode,
}) {
  // 출발지를 모르면 답도 없다
  if (list.isEmpty) return (items: const [], fits: 0, within: false);
  final gaps = placeGaps(list, me.rows, day);
  final fit = <PlaceHit>[], miss = <PlaceHit>[], unknown = <PlaceHit>[];

  ({double go, double back, int minutes}) legs(PlaceGap g, LatLng at) {
    final (from, to) = (list[g.from].at, list[g.to].at);
    final go = placeMinutes(from, at, mode), back = placeMinutes(at, to, mode);
    final extra = g.from == g.to
        ? go
        : go + back - placeMinutes(from, to, mode);
    return (go: go, back: back, minutes: math.max(1, extra.round()));
  }

  bool reach(int minutes, PlaceGap g) =>
      minutes <= (g.from == g.to ? _farHome : _farMin);
  int near(PlaceHit a, PlaceHit b) => a.minutes.compareTo(b.minutes);
  int order(PlaceHit a, PlaceHit b) =>
      a.late == b.late ? near(a, b) : (a.late ? 1 : -1);

  void look(
    LatLng at,
    List<SchedEvent> events, {
    Club? club,
    PickupSpot? spot,
  }) {
    PlaceHit hit(int minutes, PlaceGap gap, [PlaceTrip? trip]) => PlaceHit(
      club: club,
      spot: spot,
      at: at,
      minutes: minutes,
      gap: gap,
      trip: trip,
    );
    if (events.isEmpty) {
      if (gaps.isEmpty) return;
      final l = legs(gaps.last, at);
      if (reach(l.minutes, gaps.last)) unknown.add(hit(l.minutes, gaps.last));
      return;
    }
    PlaceHit? best;
    var bestOk = false;
    for (final e in events.where((e) => e.day == day)) {
      final (start, end) = ((e.start * 60).round(), (e.end * 60).round());
      for (final gap in gaps) {
        final l = legs(gap, at);
        final trip = placeTrip(start, end, gap.leave, l.go, l.back);
        final late = math.max(0, -trip.spare), long = end - start;
        // 끝난 뒤 도착하거나 뒤 일정에 못 맞춘다
        if (late >= long || trip.back > (gap.until ?? trip.back)) continue;
        final it = hit(l.minutes, gap, trip);
        final ok = late <= long * _latePart && reach(l.minutes, gap);
        if (best == null || (ok == bestOk ? order(it, best) < 0 : ok)) {
          (best, bestOk) = (it, ok);
        }
      }
    }
    if (best != null) (bestOk ? fit : miss).add(best);
  }

  for (final c in clubs) {
    if ((c.lat, c.lng) case (
      final lat?,
      final lng?,
    ) when !_shut(c, me.gender)) {
      look((lat: lat, lng: lng), clubEvents(c), club: c);
    }
  }
  for (final s in spots) {
    if ((s.lat, s.lng) case (final lat?, final lng?)) {
      look((lat: lat, lng: lng), spotEvents(s), spot: s);
    }
  }
  // 같은 분이면 온 순서 그대로(List.sort 는 순서를 지키지 않는다)
  mergeSort(fit, compare: order);
  mergeSort(miss, compare: near);
  mergeSort(unknown, compare: near);
  return (
    items: [...(fit.isEmpty ? miss.take(3) : fit), ...unknown],
    fits: fit.length,
    within: fit.isNotEmpty,
  );
}

/// 하루의 추천을 식단표 칸으로: 시간이 겹치는 곳끼리 한 칸(분).
/// [taken] = 그날 이미 담은 팀의 시간들. 겹치는 곳은 빼서, 담으면 그 칸이 비켜난다.
List<({int start, int end, int count})> placeCells(
  DayFound found,
  List<({int start, int end})> taken,
) {
  if (!found.within) return const [];
  final trips = [
    for (final h in found.items)
      if (h.trip case final t?)
        if (!taken.any((x) => t.start < x.end && t.end > x.start)) t,
  ]..sort((a, b) => a.start.compareTo(b.start));
  final cells = <({int start, int end, int count})>[];
  for (final t in trips) {
    final last = cells.lastOrNull;
    if (last != null && t.start < last.end) {
      cells.last = (
        start: last.start,
        end: math.max(last.end, t.end),
        count: last.count + 1,
      );
    } else {
      cells.add((start: t.start, end: t.end, count: 1));
    }
  }
  return cells;
}
