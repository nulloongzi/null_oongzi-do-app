// 내 장소 계산(services/my_places.dart)과 시트(screens/places_sheet.dart).
// 표의 값은 웹 tests/places.test.js 와 같아야 한다.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/club.dart';
import 'package:nulloongzido/models/pickup_spot.dart';
import 'package:nulloongzido/screens/places_sheet.dart';
import 'package:nulloongzido/services/geocoding_service.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/services/my_places.dart';
import 'package:nulloongzido/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      );
      expect(
        u.toString(),
        'https://map.kakao.com/link/by/bicycle/'
        '%EC%B6%9C%EB%B0%9C,37.4979,127.0276/A%20B%20C,37.5133,127.1001',
      );
    });
  });

  group('기기 저장', () {
    test('담은 그대로 돌아온다', () async {
      SharedPreferences.setMockInitialValues({});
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

    test('깨진 값은 버린다', () async {
      for (final raw in ['{', '[]', '{"list":3,"mode":1,"minutes":"x"}']) {
        SharedPreferences.setMockInitialValues({'nulloong_places': raw});
        final d = await MyPlaces.load();
        expect((d.list.length, d.mode, d.minutes), (0, PlaceMode.transit, 60));
      }
      SharedPreferences.setMockInitialValues({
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

  group('시트', () {
    late List<PlaceHit> opened;

    Future<void> pump(
      WidgetTester tester,
      MyPlaces data, {
      GeoResult? found,
    }) async {
      SharedPreferences.setMockInitialValues({});
      appLang.value = 'ko';
      opened = [];
      tester.view.physicalSize = const Size(360, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: PlacesSheet(
              data: data,
              clubs: [far, mid, near],
              spots: [spot],
              onOpen: opened.add,
              pickOnMap: () async => null,
              geocode: (_) async => found,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('빈 칸·못 찾은 주소는 칸 아래에서 알리고 담지 않는다', (tester) async {
      final data = MyPlaces();
      await pump(tester, data);
      await tester.tap(find.byKey(const ValueKey('pl_save')));
      await tester.pumpAndSettle();
      expect(find.text(t('pl_err_name')), findsOneWidget);
      expect(find.text(t('pl_err_addr')), findsOneWidget);
      await tester.tap(find.text('회사'));
      await tester.enterText(find.byKey(const ValueKey('pl_addr')), '없는곳');
      await tester.tap(find.byKey(const ValueKey('pl_save')));
      await tester.pumpAndSettle();
      expect(find.text(t('pl_err_find')), findsOneWidget);
      expect(data.list, isEmpty);
    });

    testWidgets('담으면 갈 수 있는 곳이 나오고, 줄은 상세로 · 기기에 남는다', (tester) async {
      await pump(
        tester,
        MyPlaces(),
        found: GeoResult(
          gangnam.lat,
          gangnam.lng,
          '서울 강남구 강남대로 396',
          placeName: '강남역',
        ),
      );
      await tester.tap(find.text('회사'));
      await tester.enterText(find.byKey(const ValueKey('pl_addr')), '강남역');
      await tester.tap(find.byKey(const ValueKey('pl_save')));
      await tester.pumpAndSettle();
      expect(find.text('강남역 · 서울 강남구 강남대로 396'), findsOneWidget);
      expect(find.text(tf('pl_found', {'n': '3'})), findsOneWidget);
      expect(find.byKey(const ValueKey('pl_row_far')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('pl_row_near')));
      expect(opened.single.club, near);
      expect((await MyPlaces.load()).list.single.name, '회사');
    });

    testWidgets('수단·가는 길을 바꾸면 다시 찾고, 장소를 지울 수 있다', (tester) async {
      final data = MyPlaces(
        list: [
          const MyPlace(name: '집', addr: '수원역', at: suwon),
          const MyPlace(name: '회사', addr: '강남역', at: gangnam),
        ],
        minutes: 30,
      );
      await pump(tester, data);
      expect(find.text(t('pl_none_near')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('pl_mode_car')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('pl_to')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tf('pl_on_way', {'name': '회사'})).last);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('pl_row_mid')), findsOneWidget);
      expect(find.textContaining('분 더'), findsWidgets);
      expect((await MyPlaces.load()).mode, PlaceMode.car);

      await tester.tap(find.text(t('pl_del')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('pl_del')).last);
      await tester.pumpAndSettle();
      expect(data.list.single.name, '회사');
      expect(find.byKey(const ValueKey('pl_to')), findsNothing);
    });
  });
}
