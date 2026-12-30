// 내 일정: 계산(my_week.dart) · 저장 · 일정 시트 · 요일별 지도 · 식단표 칸.
// 계산 표의 값은 웹 tests/places.test.js 의 '내 일정'·'식단표'와 같아야 한다.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/club.dart';
import 'package:nulloongzido/screens/places_map_screen.dart';
import 'package:nulloongzido/screens/places_week_sheet.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/services/my_places.dart';
import 'package:nulloongzido/services/my_week.dart';
import 'package:nulloongzido/services/place_route.dart';
import 'package:nulloongzido/services/schedule_parse.dart';
import 'package:nulloongzido/theme.dart';
import 'package:nulloongzido/widgets/diet_grid.dart';
import 'package:nulloongzido/widgets/places_map.dart';
import 'package:nulloongzido/widgets/week_day_chip.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/device_store.dart';

const gangnam = (lat: 37.4979, lng: 127.0276);
const suwon = (lat: 37.2659, lng: 127.0001);
const jamsil = (lat: 37.5133, lng: 127.1001);
const places = [
  MyPlace(name: '집', addr: '', at: suwon),
  MyPlace(name: '회사', addr: '', at: gangnam),
  MyPlace(name: '알바', addr: '', at: jamsil),
];

WeekRow row(int place, String days, String start, String end) =>
    WeekRow(place: place, days: days.split(''), start: start, end: end);
List<WeekRow> work() => [row(1, '월화수목금', '09:00', '17:00')];

// 회사 바로 옆
Club club(String id, String schedule, {String? target, LatLng at = gangnam}) =>
    Club(
      id: id,
      name: id,
      lat: at.lat,
      lng: at.lng,
      schedule: schedule,
      target: target,
    );

DayFound findOn(
  List<Club> clubs,
  List<WeekRow> rows,
  String day, {
  String gender = '',
}) => findForDay(
  clubs,
  const [],
  list: places,
  me: MyWeek(rows: rows, play: [day], gender: gender),
  day: day,
  mode: PlaceMode.transit,
);
List<String> names(DayFound r) => [for (final h in r.items) h.id];

void main() {
  group('계산', () {
    test('빈 시간: 회사원 · 일정 없는 날 · 두 일정 사이 · 장소 없는 일정 · 자정을 넘긴 일정', () {
      List<PlaceGap> gaps(List<WeekRow> rows, String day) =>
          placeGaps(places, rows, day);
      expect(gaps(work(), '월'), [
        (from: 0, to: 1, leave: null, until: 540),
        (from: 1, to: 0, leave: 1020, until: null),
      ]);
      expect(gaps(work(), '토'), [(from: 0, to: 0, leave: null, until: null)]);
      final both = [
        row(2, '화목', '18:00', '22:00'),
        row(1, '월화수목', '09:00', '16:00'),
      ];
      expect(gaps(both, '화')[1], (from: 1, to: 2, leave: 960, until: 1080));
      expect(gaps(both, '화')[2], (from: 2, to: 0, leave: 1320, until: null));
      // 회사에서 나와 장소 없는 약속까지 있으면, 약속이 끝난 뒤에도 회사에서 나선다고 본다
      expect(gaps([...work(), row(-1, '월', '17:00', '19:00')], '월')[1], (
        from: 1,
        to: 0,
        leave: 1140,
        until: null,
      ));
      final night = [row(1, '월', '22:00', '06:00')];
      expect(gaps(night, '화'), [(from: 1, to: 0, leave: 360, until: null)]);
      expect(gaps(night, '월').length, 1);
      // 겹친 일정은 하나로
      expect(
        gaps([
          row(1, '월', '09:00', '18:00'),
          row(2, '월', '10:00', '12:00'),
        ], '월')[1].leave,
        1080,
      );
    });

    test('집: 이름이 먼저, 없으면 일정에 안 쓴 첫 장소', () {
      MyPlace p(String n) => MyPlace(name: n, addr: '', at: suwon);
      final rows = [row(0, '월', '09:00', '17:00')];
      expect(placeHome([p('회사'), p('자취방')], rows), 1);
      expect(placeHome([p('회사')], rows), 0);
      expect(placeHome([], []), -1);
    });

    test('도착: 시작 전이면 맞음, 운동 시간의 1/3 까지는 늦음으로 뒤에, 넘으면 뺀다', () {
      // 회사 옆이라 대중교통 준비 15분 → 17:15 도착
      final r = findOn(
        [
          club('late40', '월 16:35~18:35'),
          club('late45', '월 16:30~18:30'),
          club('ok', '월 19:00~21:00'),
          club('gone', '월 10:00~12:00'),
        ],
        work(),
        '월',
      );
      expect(names(r), ['ok', 'late40']);
      expect([for (final h in r.items) h.trip!.spare], [105, -40]);
      expect((r.fits, r.within), (2, true));
    });

    test('시간이 맞는 곳이 없으면 아쉽게 늦는 곳을, 이미 끝난 곳은 그래도 안 보인다', () {
      final r = findOn(
        [club('late45', '월 16:30~18:30'), club('gone', '월 10:00~12:00')],
        work(),
        '월',
      );
      expect(names(r), ['late45']);
      expect((r.fits, r.within), (0, false));
    });

    test('뒤 일정에 못 맞추면 뺀다. 일정 앞의 빈 시간에도 갈 수 있다', () {
      final sat = [row(2, '토', '13:00', '18:00')];
      final r = findOn(
        [
          club('am', '토 09:00~11:00'),
          club('noon', '토 11:00~13:00'),
          club('pm', '토 20:00~22:00'),
        ],
        sat,
        '토',
      );
      expect(names(r), unorderedEquals(['am', 'pm']));
      final am = r.items.firstWhere((h) => h.id == 'am');
      expect(am.gap, (from: 0, to: 2, leave: null, until: 780));
      expect(am.trip!.spare, 0);
    });

    test('하루 두 타임이면 맞는 쪽을 고른다', () {
      final r = findOn(
        [club('two', '월 14:00~16:00/월 19:00~21:00')],
        work(),
        '월',
      );
      expect(r.items.single.trip!.start, 1140);
    });

    test('성별 전용은 반대쪽만 빼고, 안 정했으면 그대로. 이름으로 넘겨짚지 않는다', () {
      final list = [
        club('f', '월 19:00~21:00', target: '성인, 여성전용 (초보환영)'),
        club('m', '월 19:00~21:00', target: '무관, 남성전용'),
        club('구리남자', '월 19:00~21:00', target: '성인'),
      ];
      expect(names(findOn(list, work(), '월', gender: 'm')), ['m', '구리남자']);
      expect(names(findOn(list, work(), '월', gender: 'f')), ['f', '구리남자']);
      expect(findOn(list, work(), '월').fits, 3);
    });

    test('시각을 모르는 팀은 맨 뒤에, 수에는 넣지 않는다. 너무 먼 곳은 일정 없는 날에도 뺀다', () {
      final r = findOn(
        [
          club('blank', ''),
          club('ok', '토 14:00~17:00'),
          club('busan', '토 14:00~17:00', at: (lat: 35.16, lng: 129.06)),
        ],
        work(),
        '토',
      );
      expect(names(r), ['ok', 'blank']);
      expect(r.fits, 1);
    });

    test('막힌 시간: 자정을 넘긴 일정은 다음 날로 나눈다', () {
      final rows = [
        row(-1, '일', '22:00', '02:00'),
        row(-1, '월', '09:00', '17:00'),
        row(-1, '월', '18:00', '00:00'),
      ];
      List<(int, int)> at(String d) => [
        for (final b in placeBusy(rows, d)) (b.start, b.end),
      ];
      expect(at('월'), [(0, 120), (540, 1020), (1080, 1440)]);
      expect(at('일'), [(1320, 1440)]);
      expect(at('화'), isEmpty);
    });

    test('추천 칸: 겹치는 곳끼리 묶어 세고, 담은 팀과 겹치면 비켜난다', () {
      PlaceHit hit(int start, int end) => PlaceHit(
        at: gangnam,
        minutes: 1,
        trip: placeTrip(start, end, null, 0, 0),
      );
      final items = [
        hit(1200, 1320),
        hit(1140, 1260),
        hit(600, 720),
        const PlaceHit(at: gangnam, minutes: 1),
      ];
      final found = (items: items, fits: 3, within: true);
      expect(placeCells(found, []), [
        (start: 600, end: 720, count: 1),
        (start: 1140, end: 1320, count: 2),
      ]);
      expect(placeCells(found, [(start: 1140, end: 1260)]), [
        (start: 600, end: 720, count: 1),
      ]);
      expect(placeCells((items: items, fits: 0, within: false), []), isEmpty);
    });

    test('장소가 없으면 추천하지 않는다', () {
      final r = findForDay(
        [club('ok', '월 19:00~21:00')],
        const [],
        list: const [],
        me: MyWeek(play: ['월']),
        day: '월',
        mode: PlaceMode.transit,
      );
      expect((r.items.length, r.fits, r.within), (0, 0, false));
    });
  });

  test('그날만 다른 일정: 오늘부터 7일 · 하루 빼기 · 여러 날 비우기 · 비는 날에 하루 넣기', () {
    final now = DateTime(2026, 12, 30, 23, 50); // 수요일
    final week = placeWeek(now);
    expect(
      [
        for (final i in const [0, 2, 6]) (week[i].day, placeDate(week[i].date)),
      ],
      [('수', '2026-12-30'), ('금', '2027-01-01'), ('화', '2027-01-05')],
    );
    final me = MyWeek(
      rows: [...work(), row(2, '금', '18:00', '22:00')],
      play: ['월'],
    );
    List<String> days() => [for (final r in me.next7(now).rows) r.days.join()];
    final (fri, mon) = (DateTime(2027, 1, 1), DateTime(2027, 1, 4));
    expect(days(), ['수목금월화', '금']);
    me.flip(me.rows[0], fri); // 회사만 쉬고 알바는 간다
    expect(days(), ['수목월화', '금']);
    expect(week.where(me.playOn).map((w) => w.day), ['금', '월']);
    me.flip(me.rows[0], fri);
    expect(days(), ['수목금월화', '금']);
    me.off = [DaysOff('2026-12-31', '2027-01-04')];
    expect(days(), ['수화', '']);
    me.flip(me.rows[0], mon);
    expect(days(), ['수월화', '']);
    me.flip(me.rows[0], mon);
    expect(days(), ['수화', '']);
    expect([...me.rows[0].off, ...me.rows[0].on], isEmpty);
    expect(me.rows[0].days, hasLength(5)); // 매주 일정은 그대로
  });

  group('기기 저장', () {
    test('지난 날짜와 거꾸로 된 기간은 버린다', () async {
      const old = '2020-01-01', far = '2999-01-01';
      emptyDevice({
        'nulloong_places': jsonEncode({
          'me': {
            'rows': [
              {
                'days': ['월'],
                'start': '09:00',
                'end': '17:00',
                'off': [old, far, 3],
                'on': 'x',
              },
            ],
            'off': [
              {'from': old, 'to': old},
              {'from': old, 'to': far},
              {'from': far, 'to': old},
              null,
            ],
          },
        }),
      });
      final me = (await MyPlaces.load()).me!;
      expect((me.rows.single.off.join(), me.rows.single.on.length), (far, 0));
      expect(me.off.map((o) => (o.from, o.to)), [(old, far)]);
    });

    test('이상한 줄은 버리고 요일은 순서대로', () async {
      emptyDevice({
        'nulloong_places': jsonEncode({
          'me': {
            'rows': [
              {
                'place': 'x',
                'days': ['수', '월', '?'],
                'start': '09:00',
                'end': '17:00',
              },
              {'start': '25:00', 'end': '1'},
              null,
            ],
            'play': ['일', '월'],
            'gender': 'z',
          },
        }),
      });
      expect(jsonDecode(jsonEncode((await MyPlaces.load()).me)), {
        'rows': [
          {
            'place': -1,
            'days': ['월', '수'],
            'start': '09:00',
            'end': '17:00',
            'off': [],
            'on': [],
          },
        ],
        'play': ['월', '일'],
        'gender': '',
        'off': [],
      });
    });

    test('다른 설정과 섞지 않는다(백업에서 빼는 파일에만)', () async {
      emptyDevice();
      final d = MyPlaces(
        list: [...places],
        me: MyWeek(rows: work()),
      );
      expect(await d.save(), isTrue);
      final shared = await SharedPreferences.getInstance();
      expect(shared.getKeys(), isEmpty);
      expect((await MyPlaces.load()).me!.rows.single.place, 1);
    });

    test('그 파일은 구글 드라이브 백업과 새 폰으로 옮기기에서 빠져 있다', () {
      String read(String f) =>
          File('android/app/src/main/$f').readAsStringSync();
      const skip = '<exclude domain="sharedpref" path="nulloong_places.xml" />';
      expect(skip.allMatches(read('res/xml/backup_rules.xml')).length, 1);
      expect(
        skip.allMatches(read('res/xml/data_extraction_rules.xml')).length,
        2,
      );
      final manifest = read('AndroidManifest.xml');
      expect(manifest, contains('fullBackupContent="@xml/backup_rules"'));
      expect(
        manifest,
        contains('dataExtractionRules="@xml/data_extraction_rules"'),
      );
    });

    test('장소를 지우면 번호가 맞춰진다', () {
      final rows = [
        for (final p in [0, 1, 2, -1]) row(p, '월', '09:00', '10:00'),
      ];
      dropPlace(rows, 1);
      expect([for (final r in rows) r.place], [0, -1, 1, -1]);
    });
  });

  final clubs = [
    club('저녁팀', '월 19:00~21:00, 수 19:00~21:00'),
    club('늦는팀', '월 16:45~18:45'),
    club('낮팀', '월 10:00~12:00'),
    club('여자팀', '월 19:00~21:00', target: '성인, 여성전용'),
  ];

  void screen(WidgetTester tester) {
    appLang.value = 'ko';
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  group('지도에서', () {
    late PlacesScene scene;
    late ValueChanged<String> pick;
    late List<(LatLng, LatLng)> asked;
    Completer<void>? hold; // 길이 오는 때를 늦춘다

    Future<void> pump(WidgetTester tester, MyPlaces data, {String? day}) async {
      emptyDevice();
      screen(tester);
      asked = [];
      hold = null;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: PlacesMapScreen(
            data: data,
            clubs: clubs,
            spots: const [],
            center: gangnam,
            day: day,
            loadRoute: (from, to, mode, {via}) async {
              asked.add((from, to));
              await hold?.future;
              return PlaceRoute(1800, [
                RouteSeg('subway', [from, to]),
              ]);
            },
            map: (s, f) {
              scene = s;
              pick = f;
              return const SizedBox.expand();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Finder key(String k) => find.byKey(ValueKey(k));
    WeekDayChip chip(WidgetTester tester, String k) =>
        tester.widget<WeekDayChip>(key(k));
    String now(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('pl_now'))).data!;

    testWidgets('처음이면 한 번 묻고, 정하면 요일마다 시간이 맞는 팀만', (tester) async {
      final data = MyPlaces(list: [...places]);
      await pump(tester, data);
      // 회사가 평일 9~17시로 채워져 있고, 요일마다 갈 수 있는 곳 수가 보인다
      expect(chip(tester, 'wk_play_월').count, 3);
      expect(chip(tester, 'wk_day_0_금').on, isTrue);
      await tester.tap(key('wk_m'));
      await tester.pumpAndSettle();
      expect(chip(tester, 'wk_play_월').count, 2);
      await tester.tap(key('wk_play_수'));
      await tester.tap(key('wk_play_월'));
      // 일정 줄을 더하고 지운다. 평일 묶음은 한 번에
      await tester.tap(key('wk_add'));
      await tester.pumpAndSettle();
      await tester.tap(key('wk_weekdays_1'));
      await tester.pumpAndSettle();
      expect(chip(tester, 'wk_day_1_월').on, isTrue);
      await tester.tap(key('wk_del_1'));
      await tester.pumpAndSettle();
      asked.clear();
      await tester.tap(key('wk_save'));
      await tester.pumpAndSettle();

      final me = (await MyPlaces.load()).me!;
      expect((me.play.join(), me.gender, me.rows.length), ('월수', 'm', 1));
      expect(key('pl_time'), findsNothing);
      expect(chip(tester, 'pl_day_화').rest, isTrue); // 운동할 요일이 아니면 흐리게
      await tester.tap(key('pl_day_월'));
      await tester.pumpAndSettle();
      expect(now(tester), '월 · 갈 수 있는 곳 2곳');
      expect(scene.pins.map((p) => (p.id, p.late)), [
        ('저녁팀', false),
        ('늦는팀', true),
      ]);
      expect(scene.ends.map((p) => p.name), ['회사', '집']);
      expect(asked, isEmpty); // 고르기 전에는 길을 묻지 않는다

      // 고르면 가는 길과 오는 길을 따로 받아 도착 시각을 고친다: 17:00 + 30분
      // 길이 오기 전에는 직선을 그리지 않고 찾는 중이라고만 한다
      final road = hold = Completer<void>();
      pick('저녁팀');
      await tester.pump();
      expect(now(tester), t('pl_loading'));
      expect(scene.route, isNull);
      road.complete();
      await tester.pumpAndSettle();
      expect(now(tester), '17:30 도착, 1시간 30분 여유');
      expect(asked, [(gangnam, gangnam), (gangnam, suwon)]);
      expect(find.text('21:30'), findsOneWidget);
    });

    testWidgets('그냥 닫으면 예전 화면 그대로, 다시 묻지 않는다', (tester) async {
      final data = MyPlaces(list: [...places]);
      await pump(tester, data);
      await tester.tap(find.byIcon(Icons.close).first);
      await tester.pumpAndSettle();
      expect(key('wk_save'), findsNothing);
      expect(key('pl_time'), findsOneWidget);
      expect((await MyPlaces.load()).me, isNotNull);
    });

    testWidgets('고른 요일부터 열고, 새 장소를 담으러 가서 집을 지워도 줄은 회사 그대로', (tester) async {
      final data = MyPlaces(
        list: [...places],
        me: MyWeek(rows: work(), play: ['월', '수']),
      );
      await pump(tester, data, day: '수');
      expect(now(tester), startsWith('수 · '));
      await tester.tap(key('pl_week'));
      await tester.pumpAndSettle();
      await tester.tap(key('wk_place_0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('wk_new_place')));
      await tester.pumpAndSettle();
      await tester.tap(key('pl_del_0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('pl_del')).last);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.close).last);
      await tester.pumpAndSettle();
      await tester.tap(key('wk_save'));
      await tester.pumpAndSettle();
      expect(data.list[data.me!.rows.single.place].name, '회사');
    });

    testWidgets('고른 날의 일정을 누르면 그날만 빠지고 다시 누르면 돌아온다. 여러 날은 내 일정에서', (
      tester,
    ) async {
      final data = MyPlaces(
        list: [...places],
        me: MyWeek(rows: work(), play: ['수']),
      );
      await pump(tester, data, day: '월');
      final before = now(tester);
      expect(chip(tester, 'pl_day_월').rest, isTrue);
      await tester.tap(key('pl_busy_0'));
      await tester.pumpAndSettle();
      expect(chip(tester, 'pl_day_월').rest, isFalse);
      expect(scene.ends.map((p) => p.name), ['집']); // 회사가 아니라 집에서 나선다
      final saved = (await MyPlaces.load()).me!.rows.single;
      expect((saved.off.length, saved.days.length), (1, 5));
      await tester.tap(key('pl_busy_0'));
      await tester.pumpAndSettle();
      expect(now(tester), before);

      await tester.tap(key('pl_week'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('wk_off_add'));
      await tester.tap(key('wk_off_add'));
      await tester.pumpAndSettle();
      // 달력에서 끝나는 날 고르기: 그대로 확인하면 오늘 하루
      await tester.tap(key('wk_off_to_0'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(key('wk_save'));
      await tester.tap(key('wk_save'));
      await tester.pumpAndSettle();
      final off = (await MyPlaces.load()).me!.off.single;
      final today = placeDate(DateTime.now());
      expect((off.from, off.to), (today, today));
      expect(tester.takeException(), isNull);
    });

    testWidgets('작은 화면 · 큰 글자에서도 넘치지 않는다', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      final data = MyPlaces(
        list: [...places],
        me: MyWeek(rows: work(), play: ['월']),
      );
      await pump(tester, data);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      await tester.tap(key('pl_week'));
      await tester.pumpAndSettle();
      expect(find.byType(PlacesWeekSheet), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  testWidgets('식단표: 내 일정은 그림, 추천은 곳의 수. 누르면 부른다. 자정을 넘긴 팀은 칸 안에서 자른다', (
    tester,
  ) async {
    screen(tester);
    final tapped = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: DietGrid(
              teams: [
                DietTeam(
                  name: '밤팀',
                  isCustom: false,
                  slotIdx: 0,
                  events: const [SchedEvent('금', 22, 25)],
                ),
              ],
              blocks: [
                DietBlock(
                  at: const SchedEvent('월', 9, 17),
                  icon: Icons.work_outline_rounded,
                  label: '회사',
                  onTap: () => tapped.add('mine'),
                ),
                DietBlock(
                  at: const SchedEvent('월', 19, 21),
                  count: 2,
                  label: '추천',
                  onTap: () => tapped.add('cell'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.work_outline_rounded));
    await tester.tap(find.text('2'));
    expect(tapped, ['mine', 'cell']);
    final grid = tester.getRect(find.byType(DietGrid));
    expect(
      tester.getRect(find.text('밤팀')).bottom,
      lessThanOrEqualTo(grid.bottom),
    );
    expect(tester.takeException(), isNull);
  });
}
