// 데이터 신뢰도 줄 + 신고 다이얼로그.
// guidelines.html 이 '6개월 점검'과 '영업일 7일 내 확인'을 약속했는데 화면에 표시도
// 창구도 없으면 문서만 있는 약속이 된다. 그 둘이 실제로 뜨는지 고정한다.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/services/data_repository.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/services/support_service.dart';
import 'package:nulloongzido/theme.dart';
import 'package:nulloongzido/widgets/data_trust_row.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget host(Widget child) => MaterialApp(
  theme: AppTheme.light,
  home: Scaffold(body: child),
);

void main() {
  group('isStaleData', () {
    final now = DateTime(2026, 9, 6);

    test('6개월 넘으면 오래된 것', () {
      expect(isStaleData(DateTime(2026, 1, 1), null, now: now), isTrue);
    });

    test('6개월 안이면 아니다', () {
      expect(isStaleData(DateTime(2026, 8, 1), null, now: now), isFalse);
    });

    test('확인일을 모르면 낙인찍지 않는다', () {
      expect(isStaleData(null, null, now: now), isFalse);
    });

    test('data_status 가 명시되면 날짜보다 우선한다', () {
      expect(isStaleData(now, 'needs_check', now: now), isTrue);
      expect(isStaleData(now, 'dormant', now: now), isTrue);
      expect(isStaleData(now, 'active', now: now), isFalse);
    });
  });

  testWidgets('오래된 항목은 ⚠️ 와 확인 필요가 함께 뜬다', (tester) async {
    await tester.pumpWidget(
      host(
        DataTrustRow(
          kind: 'club',
          targetId: 'c1',
          targetName: '강남배구',
          lastVerified: DateTime.now().subtract(const Duration(days: 730)),
        ),
      ),
    );
    expect(find.textContaining('⚠️'), findsOneWidget);
    expect(find.textContaining(t('dt_needs_check')), findsOneWidget);
  });

  testWidgets('최근 확인된 항목은 경고 없이 날짜만', (tester) async {
    await tester.pumpWidget(
      host(
        DataTrustRow(
          kind: 'pickup',
          targetId: 'p1',
          targetName: '잠실 크루',
          lastVerified: DateTime.now(),
        ),
      ),
    );
    expect(find.textContaining('⚠️'), findsNothing);
    expect(find.textContaining(t('dt_last_verified')), findsOneWidget);
  });

  group('신고', () {
    late FakeFirebaseFirestore db;
    late List<Map<String, dynamic>> pushCalls;
    late SupportService support;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      db = FakeFirebaseFirestore();
      pushCalls = [];
      support = SupportService(
        call: (name, data) async {
          pushCalls.add({'name': name, ...data});
          return {'status': 'ok'};
        },
        askToken: () async => 'token-1',
      );
    });

    Future<void> openDialog(WidgetTester tester) async {
      await tester.pumpWidget(
        host(
          DataTrustRow(
            kind: 'club',
            targetId: 'c1',
            targetName: '강남배구',
            lastVerified: DateTime.now(),
            repo: DataRepository(db: db, auth: MockFirebaseAuth()),
            support: support,
          ),
        ),
      );
      await tester.tap(find.text(t('dt_report')));
      await tester.pumpAndSettle();
    }

    Future<void> submit(WidgetTester tester) async {
      // 버튼은 폼 맨 아래라 낮은 화면에선 쓸어 올려야 보인다
      await tester.ensureVisible(find.text(t('rp_submit')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(t('rp_submit')));
      await tester.pumpAndSettle();
    }

    testWidgets('사유 없이 보내면 막히고, 고르면 접수된다', (tester) async {
      await openDialog(tester);
      // 대상 이름이 프리필돼야 신고자가 "어느 팀인지" 적을 필요가 없다
      expect(find.text('강남배구'), findsOneWidget);

      await submit(tester);
      expect(find.text(t('rp_need_reason')), findsOneWidget);
      expect((await db.collection('reports').get()).docs, isEmpty);

      await tester.tap(find.text(t('rp_wrong_info')));
      await tester.pumpAndSettle();
      await submit(tester);

      final docs = (await db.collection('reports').get()).docs;
      expect(docs.length, 1);
      expect(docs.first.data()['reason'], 'wrong_info');
      expect(docs.first.data()['target_id'], 'c1');
      // 메일을 비우면 칸 자체를 안 보낸다(규칙이 빈 메일을 거부한다)
      expect(docs.first.data().containsKey('contact'), isFalse);
    });

    testWidgets('메일 모양이 틀리면 막고, 맞으면 함께 보낸다', (tester) async {
      await openDialog(tester);
      await tester.tap(find.text(t('rp_wrong_info')));
      final contact = find.byType(TextField).last;
      await tester.enterText(contact, 'name@');
      await submit(tester);
      expect(find.text(t('rp_contact_invalid')), findsOneWidget);
      expect((await db.collection('reports').get()).docs, isEmpty);

      await tester.enterText(contact, 'name@example.com');
      await submit(tester);
      final docs = (await db.collection('reports').get()).docs;
      expect(docs.single.data()['contact'], 'name@example.com');
    });

    testWidgets('보낸 뒤 물어보고, 켜면 익명 접수증과 함께 등록한다', (tester) async {
      await openDialog(tester);
      await tester.tap(find.text(t('rp_wrong_info')));
      await submit(tester);
      expect(find.text(t('sp_push_ask')), findsOneWidget);
      expect(pushCalls, isEmpty);

      await tester.tap(find.text(t('sp_push_btn')));
      await tester.pumpAndSettle();
      final doc = (await db.collection('reports').get()).docs.single;
      expect(pushCalls.single['id'], doc.id);
      expect(pushCalls.single['uid'], doc.data()['reporter_uid']);
      expect(pushCalls.single['device'], {'fcm': 'token-1'});
      expect(find.text(t('sp_push_on')), findsOneWidget);
    });

    testWidgets('괜찮아요를 누르면 기기 정보를 보내지 않는다', (tester) async {
      await openDialog(tester);
      await tester.tap(find.text(t('rp_wrong_info')));
      await submit(tester);
      await tester.tap(find.text(t('sp_push_later')));
      await tester.pumpAndSettle();
      expect(pushCalls, isEmpty);
    });
  });
}
