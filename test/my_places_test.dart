// 내 장소: 계산(my_places.dart) · 경로(place_route.dart) · 지도 화면(places_map_screen.dart) · 장소 시트.
// 표의 값은 웹 tests/places.test.js 와 같아야 한다.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/club.dart';
import 'package:nulloongzido/models/pickup_spot.dart';
import 'package:nulloongzido/screens/places_map_screen.dart';
import 'package:nulloongzido/screens/places_sheet.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/services/my_places.dart';
import 'package:nulloongzido/services/my_week.dart';
import 'package:nulloongzido/services/place_route.dart';
import 'package:nulloongzido/services/place_search.dart';
import 'package:nulloongzido/widgets/app_sheet.dart';
import 'package:nulloongzido/theme.dart';
import 'package:nulloongzido/widgets/places_map.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/device_store.dart';

const gangnam = (lat: 37.4979, lng: 127.0276);
const suwon = (lat: 37.2659, lng: 127.0001);
const jamsil = (lat: 37.5133, lng: 127.1001);

Club club(String id, double lat, double lng, String schedule) =>
    Club(id: id, name: '팀 $id', lat: lat, lng: lng, schedule: schedule);

final near = club('near', 37.50, 127.03, '화 19:00~22:00');
final mid = club('mid', 37.38, 127.012, '토요일 14:00~17:00');
final far = club('far', 35.16, 129.06, '매일 19:00~21:00');
final spot = PickupSpot(
  id: 'pk',
  title: '픽업',
  lat: 37.51,
  lng: 127.09,
  scheduleText: '비정기 화',
);

List<String> ids(({List<PlaceHit> items, bool within}) r) => [
  for (final h in r.items) h.id,
];

void main() {
  group('계산', () {
    test('수단별 분 — 웹과 같은 표', () {
      Map<String, int> row(LatLng a, LatLng b) => {
        for (final m in PlaceMode.values) m.name: placeMinutes(a, b, m).round(),
      };
      expect(row(gangnam, jamsil), {
        'walk': 115,
        'bike': 46,
        'pm': 40,
        'transit': 37,
        'car': 30,
      });
      expect(row(suwon, gangnam), {
        'walk': 449,
        'bike': 171,
        'pm': 147,
        'transit': 99,
        'car': 70,
      });
    });

    test('가까운 순, 좌표 없는 곳은 빼고, 없으면 가장 가까운 3곳', () {
      final none = PickupSpot(id: 'x', title: '좌표 없음');
      final r = findFromPlace(
        [far, mid, near],
        [spot, none],
        from: gangnam,
        mode: PlaceMode.transit,
        minutes: 60,
      );
      expect(ids(r), ['near', 'pk', 'mid']);
      expect(r.within, isTrue);
      final r2 = findFromPlace(
        [far, mid, near],
        [spot],
        from: (lat: 36.35, lng: 127.38),
        mode: PlaceMode.walk,
        minutes: 15,
      );
      expect(r2.within, isFalse);
      expect(ids(r2), ['mid', 'pk', 'near']);
    });

    test("요일: '토요일'의 '일'은 일요일이 아니고, '매일'은 늘 맞는다", () {
      List<String> on(String d) => ids(
        findFromPlace(
          [mid, near, far],
          [spot],
          from: gangnam,
          mode: PlaceMode.transit,
          minutes: 60,
          day: d,
        ),
      );
      expect(on('화'), ['near', 'pk']);
      expect(on('일'), ['far']); // 멀어서 가장 가까운 곳으로 나온다
    });

    test('가는 길: 사이에 있는 팀만, 더 걸리는 시간으로', () {
      final r = findFromPlace(
        [club('behind', 37.17, 127.0, ''), mid],
        const [],
        from: suwon,
        to: gangnam,
        mode: PlaceMode.car,
        minutes: 30,
      );
      expect(ids(r), ['mid']);
      expect(r.items.single.minutes, inInclusiveRange(7, 20));
    });

    test('길찾기 주소: 킥보드는 자전거 길, 이름의 쉼표·빗금은 빈칸', () {
      final u = placeRouteUrl(
        gangnam,
        PlaceHit(
          club: Club(id: 'a', name: 'A,B/C'),
          at: jamsil,
          minutes: 1,
        ),
        PlaceMode.pm,
        fromLabel: '출발',
        toLabel: '도착',
      );
      expect(
        u.toString(),
        'https://map.kakao.com/link/by/bicycle/'
        '%EC%B6%9C%EB%B0%9C,37.4979,127.0276/A%20B%20C,37.5133,127.1001',
      );
      // 들러 가기: 대중교통만 경유지를 못 받아 팀까지만
      int stops(PlaceMode m) => placeRouteUrl(
        gangnam,
        PlaceHit(club: near, at: jamsil, minutes: 1),
        m,
        fromLabel: '출발',
        toLabel: '도착',
        to: suwon,
      ).pathSegments.length;
      expect(stops(PlaceMode.car) - stops(PlaceMode.transit), 1);
    });
  });

  group('기기 저장', () {
    test('담은 그대로 돌아온다', () async {
      emptyDevice();
      final d = await MyPlaces.load();
      expect((d.list.length, d.mode, d.minutes), (0, PlaceMode.transit, 60));
      d.list.add(const MyPlace(name: '집', addr: '수원역', at: suwon));
      d.mode = PlaceMode.pm;
      d.minutes = 30;
      expect(await d.save(), isTrue);
      final b = await MyPlaces.load();
      expect((b.list.single.name, b.list.single.at), ('집', suwon));
      expect((b.mode, b.minutes), (PlaceMode.pm, 30));
    });

    test('예전 자리(2.17.0)의 장소를 옮겨 오고, 그 자리는 비운다', () async {
      emptyDevice();
      SharedPreferences.setMockInitialValues({
        'nulloong_places': jsonEncode({
          'list': [const MyPlace(name: '집', addr: '', at: suwon)],
        }),
      });
      expect((await MyPlaces.load()).list.single.name, '집');
      final old = await SharedPreferences.getInstance();
      expect(old.containsKey('nulloong_places'), isFalse);
      expect((await MyPlaces.load()).list.single.name, '집');
      await MyPlaces.forget(); // 계정을 지울 때
      expect((await MyPlaces.load()).list, isEmpty);
    });

    test('깨진 값은 버린다', () async {
      for (final raw in ['{', '[]', '{"list":3,"mode":1,"minutes":"x"}']) {
        emptyDevice({'nulloong_places': raw});
        final d = await MyPlaces.load();
        expect((d.list.length, d.mode, d.minutes), (0, PlaceMode.transit, 60));
      }
      emptyDevice({
        'nulloong_places': jsonEncode({
          'list': [
            {'name': '집', 'lat': 37, 'lng': 127},
            {'name': '', 'lat': 37, 'lng': 127},
            {'name': '회사', 'lat': 'x', 'lng': 127},
          ],
        }),
      });
      expect((await MyPlaces.load()).list.map((p) => p.name), ['집']);
    });
  });

  test('서버 경로: 좌표는 [경도, 위도], 모양이 다르면 null', () {
    final r = PlaceRoute.parse({
      'seconds': 600,
      'segs': [
        {
          'kind': 'walk',
          'path': [
            [127, 37.5],
            [127.1, 37.6],
            ['x', 1],
          ],
        },
      ],
    })!;
    expect((r.seconds, r.straight, r.segs.single.kind), (600, false, 'walk'));
    expect(r.segs.single.path, [
      (lat: 37.5, lng: 127.0),
      (lat: 37.6, lng: 127.1),
    ]);
    for (final bad in [
      null,
      {},
      {'seconds': 1, 'segs': []},
      {'seconds': 'x', 'segs': []},
    ]) {
      expect(PlaceRoute.parse(bad), isNull);
    }
  });

  test('서버 검색 결과: 좌표나 이름이 없으면 버린다', () {
    final s = PlaceSpot.parse({
      'name': '강남역',
      'road': '서울 강남구 강남대로 396',
      'jibun': '서울 강남구 역삼동 858',
      'lat': 37.4979,
      'lng': 127.0276,
    })!;
    expect((s.title, s.at), ('강남역', gangnam));
    expect(s.line, '강남역 · 서울 강남구 강남대로 396');
    expect(PlaceSpot.parse({'jibun': '역삼동', 'lat': 1, 'lng': 2})!.line, '역삼동');
    for (final bad in [
      null,
      {'name': 'x', 'lat': 'a', 'lng': 1},
      {'lat': 1, 'lng': 2},
    ]) {
      expect(PlaceSpot.parse(bad), isNull);
    }
  });

  group('장소 정하기', () {
    const station = PlaceSpot(
      name: '강남역',
      road: '서울 강남구 강남대로 396',
      at: gangnam,
    );
    late ValueChanged<LatLng> move;
    bool? closed;

    Future<void> pump(
      WidgetTester tester,
      MyPlaces data, {
      List<PlaceSpot>? found = const [station],
    }) async {
      emptyDevice();
      appLang.value = 'ko';
      closed = null;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => closed = await showAppSheet<bool>(
                context,
                child: PlacesSheet(
                  data: data,
                  center: suwon,
                  search: (_) async => found,
                  addressOf: (_) async => '옮긴 주소',
                  map: (_, onStop) {
                    move = onStop;
                    return const SizedBox.expand();
                  },
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    Future<void> type(WidgetTester tester, String q) async {
      await tester.enterText(find.byKey(const ValueKey('pl_query')), q);
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
    }

    String title(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('sp_title'))).data!;

    testWidgets('회사 추가 → 찾기 → 지도에서 확인 → 담기', (tester) async {
      final data = MyPlaces();
      await pump(tester, data);
      await tester.tap(find.byKey(const ValueKey('pl_add_pl_n_work')));
      await type(tester, '강남');
      await tester.tap(find.byKey(const ValueKey('pl_hit_0')));
      await tester.pumpAndSettle();
      expect(title(tester), '강남역');
      move(gangnam); // 지도가 막 멈춘 그 자리
      await tester.pumpAndSettle();
      expect(title(tester), '강남역');
      await tester.tap(find.byKey(const ValueKey('sp_save')));
      await tester.pumpAndSettle();
      final p = (await MyPlaces.load()).list.single;
      expect((p.name, p.addr, p.at), ('회사', '강남역 · 서울 강남구 강남대로 396', gangnam));
      expect(closed, isTrue);
    });

    testWidgets('지도를 옮기면 주소가 바뀌고, 직접 적는 이름이 비면 칸 아래에서 알린다', (tester) async {
      final data = MyPlaces();
      await pump(tester, data);
      await tester.tap(find.byKey(const ValueKey('pl_on_map')));
      await tester.pumpAndSettle();
      expect(title(tester), '옮긴 주소');
      move(gangnam);
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('pl_n_own')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('sp_save')));
      await tester.pumpAndSettle();
      expect(find.text(t('pl_err_name')), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('sp_name')), '작업실');
      await tester.tap(find.byKey(const ValueKey('sp_save')));
      await tester.pumpAndSettle();
      final p = data.list.single;
      expect((p.name, p.addr, p.at), ('작업실', '옮긴 주소', gangnam));
    });

    testWidgets('못 찾거나 검색이 안 되면 알리고 지도에서 고르기를 남긴다', (tester) async {
      await pump(tester, MyPlaces(), found: []);
      await type(tester, '없는곳');
      expect(find.textContaining("'없는곳'"), findsOneWidget);
      expect(find.byKey(const ValueKey('pl_on_map')), findsOneWidget);
    });

    testWidgets('검색이 끊기면 안내', (tester) async {
      await pump(tester, MyPlaces(), found: null);
      await type(tester, '강남');
      expect(find.text(t('pl_find_fail')), findsOneWidget);
    });

    testWidgets('담은 장소를 누르면 고치고, 지우면 기기에서도 지워진다', (tester) async {
      final data = MyPlaces(
        list: [const MyPlace(name: '집', addr: '수원역', at: suwon)],
      );
      await pump(tester, data);
      await tester.tap(find.byKey(const ValueKey('pl_mine_0')));
      await tester.pumpAndSettle();
      expect(title(tester), '수원역');
      await tester.tap(find.text('본가'));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('sp_save')));
      await tester.pumpAndSettle();
      expect((data.list.single.name, data.list.single.addr), ('본가', '수원역'));
      expect(closed, isFalse);

      await pump(tester, data);
      await tester.tap(find.byKey(const ValueKey('pl_del_0')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('pl_del')).last);
      await tester.pumpAndSettle();
      expect(data.list, isEmpty);
      expect((await MyPlaces.load()).list, isEmpty);
    });

    testWidgets('작은 화면 · 큰 글자에서도 넘치지 않는다', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pump(tester, MyPlaces());
      tester.view.physicalSize = const Size(320, 568);
      await type(tester, '강남');
      await tester.tap(find.byKey(const ValueKey('pl_hit_0')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('지도 화면', () {
    late PlacesScene scene;
    late ValueChanged<String> pick;
    late List<({LatLng from, LatLng to, LatLng? via})> asked;
    PlaceHit? opened;
    var down = false;

    // 바로 40분, 들르면 55분
    Future<PlaceRoute?> route(
      LatLng from,
      LatLng to,
      PlaceMode mode, {
      LatLng? via,
    }) async {
      asked.add((from: from, to: to, via: via));
      if (down) return null;
      return PlaceRoute(via == null ? 2400 : 3300, [
        RouteSeg('car', [from, ?via, to]),
      ]);
    }

    Future<void> pump(WidgetTester tester, List<MyPlace> list) async {
      emptyDevice();
      appLang.value = 'ko';
      asked = [];
      opened = null;
      down = false;
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => opened = await Navigator.push<PlaceHit>(
                context,
                MaterialPageRoute(
                  builder: (_) => PlacesMapScreen(
                    data: MyPlaces(
                      list: list,
                      mode: PlaceMode.car,
                      minutes: 30,
                      me: MyWeek(), // 내 일정은 이미 물어봤다
                    ),
                    clubs: [far, mid, near],
                    spots: [spot],
                    center: gangnam,
                    loadRoute: route,
                    map: (s, f) {
                      scene = s;
                      pick = f;
                      return const SizedBox.expand();
                    },
                  ),
                ),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('열기'));
      await tester.pumpAndSettle();
    }

    const home = MyPlace(name: '집', addr: '수원역', at: suwon);
    const work = MyPlace(name: '회사', addr: '강남역', at: gangnam);
    String now(WidgetTester tester) =>
        tester.widget<Text>(find.byKey(const ValueKey('pl_now'))).data!;

    testWidgets('핀을 누르면 들러 가는 길로, 다시 누르면 바로 가는 길로', (tester) async {
      await pump(tester, [home, work]);
      expect(now(tester), startsWith('바로 가면 40분'));
      expect(scene.pins.map((p) => p.id), containsAll(['near', 'mid']));
      expect(scene.ends.map((p) => p.name), ['집', '회사']);
      expect(scene.route!.segs.single.path.length, 2);

      pick('mid');
      await tester.pumpAndSettle();
      expect(now(tester), '팀 mid에 들르면 55분, 15분 더');
      expect(scene.chosen, 'mid');
      expect(scene.route!.segs.single.path[1], (lat: 37.38, lng: 127.012));
      expect(find.text('15분 더'), findsOneWidget); // 카드도 실제 시간

      pick('near');
      await tester.pumpAndSettle();
      expect(scene.chosen, 'near');
      pick('near');
      await tester.pumpAndSettle();
      expect(scene.chosen, isNull);
      expect(now(tester), startsWith('바로 가면 40분'));

      // 출발과 도착을 바꾼다
      await tester.tap(find.byKey(const ValueKey('pl_swap')));
      await tester.pumpAndSettle();
      expect((asked.last.from, asked.last.to), (gangnam, suwon));
    });

    testWidgets('손잡이를 조금 내리면 제자리, 많이 쓸어내리면 닫힌다', (tester) async {
      await pump(tester, [home, work]);
      final bar = find.byKey(const ValueKey('pl_handle'));
      await tester.timedDrag(
        bar,
        const Offset(0, 40),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(bar, findsOneWidget);
      await tester.timedDrag(
        bar,
        const Offset(0, 250),
        const Duration(seconds: 1),
      );
      await tester.pumpAndSettle();
      expect(bar, findsNothing);
    });

    testWidgets('요일을 고르면 그 요일 팀만, 도착을 주변으로 바꾸면 길이 사라진다', (tester) async {
      await pump(tester, [home, work]);
      await tester.tap(find.byKey(const ValueKey('pl_day')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(i18nDay('토')));
      await tester.pumpAndSettle();
      expect(scene.pins.map((p) => p.id), ['mid']);
      await tester.tap(find.byKey(const ValueKey('pl_to')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('pl_around')));
      await tester.pumpAndSettle();
      expect(scene.route, isNull);
    });

    testWidgets('자전거와 킥보드는 더보기에 있고, 고르면 그 이름이 보인다', (tester) async {
      await pump(tester, [home, work]);
      expect(find.text('자전거'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pl_more')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('자전거').last);
      await tester.pumpAndSettle();
      expect(find.text('자전거'), findsOneWidget);
      expect(find.text(t('pl_more')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pl_mode_walk')));
      await tester.pumpAndSettle();
      expect(find.text(t('pl_more')), findsOneWidget);
    });

    testWidgets('경로를 못 받으면 직선 어림이라고 밝힌다', (tester) async {
      await pump(tester, [home, work]);
      down = true;
      pick('mid');
      await tester.pumpAndSettle();
      expect(scene.route!.straight, isTrue);
      expect(now(tester), contains('약 '));
      expect(find.text(t('pl_straight')), findsOneWidget);
    });

    testWidgets('한 곳이면 주변: 고르기 전에는 길이 없고, 팀 보기는 그 팀을 돌려준다', (tester) async {
      await pump(tester, [work]);
      expect(asked, isEmpty);
      expect(scene.route, isNull);
      expect(find.byKey(const ValueKey('pl_swap')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pl_row_near')));
      await tester.pumpAndSettle();
      expect(now(tester), '팀 near까지 40분');
      await tester.tap(find.byKey(const ValueKey('pl_see_near')));
      await tester.pumpAndSettle();
      expect(opened?.club, near);
      expect((await MyPlaces.load()).list, isEmpty); // 바꾼 것이 없으면 쓰지 않는다
    });

    testWidgets('담은 곳이 없으면 장소 시트부터, 그냥 닫으면 지도로 돌아간다', (tester) async {
      await pump(tester, []);
      expect(find.byKey(const ValueKey('pl_query')), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.text('열기'), findsOneWidget);
    });

    testWidgets('작은 화면 · 큰 글자에서도 넘치지 않는다', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await pump(tester, [home, work]);
      tester.view.physicalSize = const Size(320, 568);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });
}
