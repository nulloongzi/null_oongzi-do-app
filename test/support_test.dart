// 고객센터: 접수증 → 내가 보낸 글 → 답글 푸시. 서버(mySupport · supportPush)는 가짜로 대신한다.
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/screens/support_sheet.dart';
import 'package:nulloongzido/services/data_repository.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/services/support_service.dart';
import 'package:nulloongzido/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, Object?> openTicket(String id) => {
  'id': id,
  'kind': 'club',
  'target_name': '강남배구',
  'reason': 'wrong_info',
  'detail': '시간이 달라요',
  'at': 1766000000000,
  'status': 'open',
};

Map<String, Object?> repliedTicket(String id) => {
  'id': id,
  'kind': 'inquiry',
  'reason': 'other',
  'detail': '관리자를 바꾸고 싶어요',
  'at': 1766000000000,
  'status': 'closed',
  'resolution': 'answered',
  'reply': '바꿔 드렸어요',
  'resolved_at': 1766100000000,
  'unseen': true,
};

void main() {
  late List<Map<String, dynamic>> calls;
  late List<Map<String, Object?>> items;
  late String pushStatus;
  late String? token;
  late SupportService service;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    calls = [];
    items = [];
    pushStatus = 'ok';
    token = 'token-1';
    service = SupportService(
      call: (name, data) async {
        calls.add({'name': name, ...data});
        if (name != 'mySupport') return {'status': pushStatus};
        final res = {
          'items': [
            for (final i in items) {...i},
          ],
        };
        if (data['seen'] == true) {
          for (final i in items) {
            i['unseen'] = false;
          }
        }
        return res;
      },
      askToken: () async => token,
    );
  });

  test('로그인 없이 보낸 글만 uid 를 증표로 보낸다', () async {
    await service.addReceipt('g1', guestUid: 'anon');
    await service.addReceipt('m1');
    await service.fetchMine();
    expect(calls.single['receipts'], [
      {'id': 'g1', 'uid': 'anon'},
    ]);
  });

  test('접수증은 30장까지만, 오래된 것부터 버린다', () async {
    for (var i = 0; i < 32; i++) {
      await service.addReceipt('r$i', guestUid: 'anon');
    }
    await service.fetchMine();
    final sent = calls.single['receipts'] as List;
    expect(sent.length, 30);
    expect((sent.first as Map)['id'], 'r2');
  });

  test('로그인한 사람은 접수증이 없어도, 확인한 뒤 처리된 답도 알린다', () async {
    expect(await service.unseenReplies(member: true), isEmpty);
    items = [repliedTicket('a'), openTicket('b')];
    final fresh = await service.unseenReplies(member: true);
    expect(fresh.map((i) => i.id), ['a']);
    await service.fetchMine(seen: true);
    expect(await service.unseenReplies(member: true), isEmpty);
  });

  test('로그인하지 않았으면 답을 기다리는 접수증이 있을 때만 확인한다', () async {
    expect(await service.unseenReplies(member: false), isEmpty);
    expect(calls, isEmpty);

    await service.addReceipt('a', guestUid: 'anon');
    items = [repliedTicket('a')];
    expect((await service.unseenReplies(member: false)).length, 1);
    await service.fetchMine(seen: true);
    calls.clear();
    expect(await service.unseenReplies(member: false), isEmpty);
    expect(calls, isEmpty);
  });

  testWidgets('답글 팝업을 닫으면 본 것으로 남긴다', (tester) async {
    items = [repliedTicket('a')];
    late BuildContext ctx;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) {
            ctx = c;
            return const SizedBox();
          },
        ),
      ),
    );
    final fresh = await service.unseenReplies(member: true);
    final closed = showReplyNotice(ctx, fresh, service: service);
    await tester.pumpAndSettle();
    expect(find.text(t('sp_new_reply')), findsOneWidget);
    await tester.tap(find.text(t('sp_new_reply_close')));
    await tester.pumpAndSettle();
    await closed;
    expect(await service.unseenReplies(member: true), isEmpty);
  });

  test('권한을 거절하면 서버를 부르지 않는다', () async {
    token = null;
    expect(await service.enablePush('a'), PushResult.denied);
    expect(calls, isEmpty);
  });

  test('이미 답이 왔으면 켠 것으로 남기지 않는다', () async {
    pushStatus = 'closed';
    expect(await service.enablePush('a'), PushResult.closed);
    expect(await service.pushIds(), isEmpty);
  });

  test('푸시 주소에서 글 id 를 읽는다', () {
    const base = 'https://do.nulloongzi.com';
    expect(supportIdFromPush({'url': '$base/support.html#t-abc'}), 'abc');
    expect(supportIdFromPush({'url': '$base/?club=1'}), isNull);
    expect(supportIdFromPush({}), isNull);
  });

  group('화면', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          home: Scaffold(
            body: SupportSheet(
              service: service,
              repo: DataRepository(
                db: FakeFirebaseFirestore(),
                auth: MockFirebaseAuth(),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('답글과 상태를 보여 준다', (tester) async {
      items = [repliedTicket('a'), openTicket('b')];
      await open(tester);
      expect(find.text('바꿔 드렸어요'), findsOneWidget);
      expect(find.text(t('sp_st_replied')), findsOneWidget);
      expect(find.text(t('sp_st_open')), findsOneWidget);
      expect(find.text(t('sp_guest_note')), findsOneWidget);
    });

    testWidgets('기다리는 글에서 푸시를 켜면 버튼이 안내로 바뀐다', (tester) async {
      items = [openTicket('b')];
      await open(tester);
      await tester.tap(find.text(t('sp_push_btn')));
      await tester.pumpAndSettle();
      expect(find.text(t('sp_push_on')), findsOneWidget);
      expect(find.text(t('sp_push_btn')), findsNothing);
    });

    testWidgets('못 불러오면 다시 불러오기를 준다', (tester) async {
      service = SupportService(
        call: (_, _) async => throw StateError('offline'),
        askToken: () async => null,
      );
      await open(tester);
      expect(find.text(t('sp_error')), findsOneWidget);
      expect(find.text(t('sp_retry')), findsOneWidget);
    });
  });
}
