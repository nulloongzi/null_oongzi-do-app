// 새 동네 알림: 사전 안내 → 권한 → 켜기. 구역 감지(NearAlert.kt)는 가짜 채널로 대신한다.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/club.dart';
import 'package:nulloongzido/models/pickup_spot.dart';
import 'package:nulloongzido/screens/near_alert_sheet.dart';
import 'package:nulloongzido/services/deep_link_service.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/services/near_alert.dart';
import 'package:nulloongzido/theme.dart';
import 'package:nulloongzido/widgets/near_alert_row.dart';
import 'package:nulloongzido/widgets/near_list_sheet.dart';
import 'package:permission_handler/permission_handler.dart';

final clubs = [
  Club(id: 'b', name: '강남배구', lat: 37.5, lng: 127.0),
  Club(id: 'a', name: '수원배구', lat: 37.26, lng: 127.02),
  Club(id: 'c', name: '쉬는팀', lat: 37.1, lng: 127.1, dataStatus: 'dormant'),
  Club(id: 'd', name: '좌표없는팀'),
];
final spots = [PickupSpot(id: 's', title: '번개배구', lat: 35.1, lng: 129.0)];

void main() {
  late List<MethodCall> calls;
  late bool on;
  late bool location;
  late bool notify;
  late bool enableOk;
  late List<Permission> asked;
  late Set<Permission> denied;
  late NearAlertService service;

  setUp(() {
    appLang.value = 'ko';
    calls = [];
    on = false;
    location = true;
    notify = true;
    enableOk = true;
    asked = [];
    denied = {};
    service = NearAlertService(
      ask: (p) async {
        asked.add(p);
        return !denied.contains(p);
      },
    );
    TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger
        .setMockMethodCallHandler(NearAlertService.channel, (call) async {
          calls.add(call);
          switch (call.method) {
            case 'state':
              return {'on': on, 'location': location, 'notify': notify};
            case 'enable':
              return on = enableOk;
            case 'disable':
              on = false;
          }
          return null;
        });
  });

  Future<void> open(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Scaffold(
          body: NearAlertSheet(clubs: clubs, spots: spots, service: service),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('쉬는 팀과 좌표 없는 팀은 빼고, 순서가 바뀌어도 같은 설정이 나온다', () {
    final s = nearAlertConfig(clubs, spots);
    final keys = [
      for (final p in (jsonDecode(s) as Map)['places'] as List) p['key'],
    ];
    expect(keys, ['club:a', 'club:b', 'spot:s']);
    expect(nearAlertConfig(clubs.reversed.toList(), spots), s);
  });

  test('스토어 빌드는 5km · 30분', () {
    final m = jsonDecode(nearAlertConfig(clubs, spots)) as Map;
    expect(m['radius'], 5000);
    expect(m['dwellMs'], 30 * 60 * 1000);
  });

  testWidgets('동의하기 전에는 권한을 묻지 않고, 동의하면 차례로 묻는다', (tester) async {
    await open(tester);
    expect(find.text(t('na_disclosure')), findsOneWidget);
    expect(asked, isEmpty);

    await tester.tap(find.text(t('na_agree')));
    await tester.pumpAndSettle();
    expect(asked, [
      Permission.location,
      Permission.locationAlways,
      Permission.notification,
    ]);
    expect(find.text(t('na_on')), findsOneWidget);

    await tester.tap(find.text(t('na_turn_off')));
    await tester.pumpAndSettle();
    expect(calls.last.method, 'disable');
    expect(find.text(t('na_agree')), findsOneWidget);
  });

  testWidgets("'항상 허용'을 거절하면 켜지 않고 설정으로 안내한다", (tester) async {
    denied = {Permission.locationAlways};
    await open(tester);
    await tester.tap(find.text(t('na_agree')));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), isNot(contains('enable')));
    expect(find.text(t('na_blocked')), findsOneWidget);
    expect(find.text(t('na_settings')), findsOneWidget);
  });

  testWidgets("'대략적인 위치'만 허용하면 켜지 않는다", (tester) async {
    location = false;
    await open(tester);
    await tester.tap(find.text(t('na_agree')));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), isNot(contains('enable')));
    expect(find.text(t('na_blocked')), findsOneWidget);
  });

  testWidgets("'새 동네 알림'만 꺼 두었으면 켜지 않는다", (tester) async {
    notify = false;
    await open(tester);
    await tester.tap(find.text(t('na_agree')));
    await tester.pumpAndSettle();
    expect(calls.map((c) => c.method), isNot(contains('enable')));
    expect(find.text(t('na_blocked')), findsOneWidget);
  });

  group('자리 창의 한 줄', () {
    late int opened;
    late int synced;

    Future<void> openRow(WidgetTester tester) async {
      opened = synced = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: NearAlertRow(
              service: service,
              onOpen: () => opened++,
              onSync: () => synced++,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('꺼져 있으면 권한을 묻지 않고 안내로 보낸다', (tester) async {
      await openRow(tester);
      await tester.tap(find.text(t('na_row_get')));
      expect(opened, 1);
      expect(asked, isEmpty);
    });

    testWidgets('켜져 있으면 바로 끈다', (tester) async {
      on = true;
      await openRow(tester);
      expect(find.text(t('na_row_on')), findsOneWidget);
      expect(synced, 1);
      await tester.tap(find.text(t('na_turn_off')));
      await tester.pumpAndSettle();
      expect(calls.last.method, 'disable');
      expect(find.text(t('na_row_get')), findsOneWidget);
    });

    testWidgets('휴대폰 설정에서 끄고 돌아오면 막혔다고 보인다', (tester) async {
      on = true;
      await openRow(tester);
      notify = false;
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text(t('na_row_blocked')), findsOneWidget);
      await tester.tap(find.text(t('na_row_fix')));
      expect(opened, 1);
    });
  });

  testWidgets('구역을 걸지 못하면 켜졌다고 하지 않는다', (tester) async {
    enableOk = false;
    await open(tester);
    await tester.tap(find.text(t('na_agree')));
    await tester.pumpAndSettle();
    expect(find.text(t('na_error')), findsOneWidget);
    expect(find.text(t('na_on')), findsNothing);
  });

  testWidgets('켜 둔 뒤 설정에서 막으면 막혔다고 보여 준다', (tester) async {
    on = true;
    location = false;
    await open(tester);
    expect(find.text(t('na_blocked')), findsOneWidget);
    expect(find.text(t('na_on')), findsNothing);
  });

  test('사전 안내에 구글이 요구하는 말이 들어 있다', () {
    appLang.value = 'ko';
    expect(t('na_disclosure'), contains('위치'));
    expect(t('na_disclosure'), contains('앱을 닫았거나 쓰지 않을 때도'));
    appLang.value = 'en';
    expect(t('na_disclosure'), contains('location'));
    expect(
      t('na_disclosure'),
      contains('even when the app is closed or not in use'),
    );
  });

  test('백그라운드 위치는 새 동네 알림에서만 쓴다', () {
    // Play 에 이 기능 하나만 신고한다. 다른 곳에서 쓰면 신고가 거짓이 된다.
    final uses = [
      for (final f in Directory('lib').listSync(recursive: true))
        if (f is File &&
            f.path.endsWith('.dart') &&
            f.readAsStringSync().contains('locationAlways'))
          f.path,
    ];
    expect(uses, ['lib/services/near_alert.dart']);
  });

  test('알린 동네가 남는 파일은 백업과 새 폰으로 옮기기에서 빠져 있다', () {
    String read(String f) => File('android/app/src/main/$f').readAsStringSync();
    const skip = '<exclude domain="sharedpref" path="near_alert.xml" />';
    expect(skip.allMatches(read('res/xml/backup_rules.xml')).length, 1);
    expect(
      skip.allMatches(read('res/xml/data_extraction_rules.xml')).length,
      2,
    );
    expect(
      read('kotlin/com/nulloongzi/nulloongzido/NearAlert.kt'),
      contains('getSharedPreferences("near_alert"'),
    );
  });

  test('여러 곳 알림의 링크는 알린 곳의 이름표를 차례로 담는다', () {
    // NearAlert.kt 는 값을 Uri.encode 로 감싼다
    final d = parseDeepLink(
      Uri.parse(
        'https://do.nulloongzi.com/?near=spot%3As1%2Cclub%3Aa%2Cclub%3Ab',
      ),
    );
    expect(d?.kind, 'near');
    expect(parseNearKeys(d!.id), [
      (pickup: true, id: 's1'),
      (pickup: false, id: 'a'),
      (pickup: false, id: 'b'),
    ]);
    for (final bad in ['', '37.5,127.0', 'team:a', 'club:']) {
      expect(parseNearKeys(bad), isEmpty, reason: bad);
    }
  });

  testWidgets('알린 곳 목록: 받은 순서대로 모두 보이고, 누르면 그곳을 돌려준다', (tester) async {
    final places = [spots.first, clubs[0], clubs[1]];
    Object? picked;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async =>
                picked = await showNearListSheet(context, places),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    final tops = [
      for (final n in ['번개배구', '강남배구', '수원배구'])
        tester.getTopLeft(find.text(n)).dy,
    ];
    expect(tops, [...tops]..sort());
    await tester.tap(find.text('번개배구'));
    await tester.pumpAndSettle();
    expect(picked, spots.first);
    expect(find.byType(NearListSheet), findsNothing);
  });
}
