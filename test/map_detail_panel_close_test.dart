// 상세 패널 닫기 — 쓸어내리기(손가락) · '닫기' 버튼(화면 낭독기). 웹 #sheetHandle 과 같은 규칙.
// 닫힘 기준(접힌 높이의 60%)은 웹 club-detail.js SHEET_CLOSE_RATIO 와 같다(design-system §3-1).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:nulloongzido/widgets/map_detail_panel.dart';

Future<void> _pump(WidgetTester tester, VoidCallback onClose) async {
  // 폰 크기(390×844). 패널은 MediaQuery 높이로 접힌·펼친 높이를 정한다
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MapDetailPanel(
          onClose: onClose,
          child: const SizedBox(height: 600, child: Text('본문')),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('손잡이는 화면 낭독기에 "닫기" 버튼으로 읽히고, 그 동작이 패널을 닫는다', (tester) async {
    final semantics = tester.ensureSemantics();
    var closed = 0;
    await _pump(tester, () => closed++);

    final handle = find.bySemanticsLabel('닫기');
    expect(handle, findsOneWidget);
    final node = tester.getSemantics(handle);
    expect(node.getSemanticsData().hasAction(SemanticsAction.tap), isTrue);

    node.owner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();
    expect(closed, 0, reason: '내려가는 모션이 끝난 뒤에 닫힌다');
    await tester.pumpAndSettle();
    expect(closed, 1);
    semantics.dispose();
  });

  testWidgets('손가락 탭은 닫지 않는다 — 닫기는 쓸어내리기로', (tester) async {
    var closed = 0;
    await _pump(tester, () => closed++);
    await tester.tap(find.bySemanticsLabel('닫기'), warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(closed, 0);
  });

  testWidgets('접힌 높이의 60% 아래로 쓸어내리면 닫히고, 덜 내리면 제자리로', (tester) async {
    var closed = 0;
    await _pump(tester, () => closed++);
    final peek = 844 * kSheetPeekRatio;
    final handle = find.bySemanticsLabel('닫기');

    // 천천히 끌어야 '튕김'이 아니라 위치로 판단한다
    // 30% 내림(높이 70%) → 닫히지 않음
    await tester.timedDrag(
      handle,
      Offset(0, peek * 0.3),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(closed, 0);

    // 50% 내림(높이 50%) → 닫힘
    await tester.timedDrag(
      handle,
      Offset(0, peek * 0.5),
      const Duration(seconds: 1),
    );
    await tester.pumpAndSettle();
    expect(closed, 1);
    expect(kSheetCloseRatio, 0.6);
  });

  testWidgets('열면 높이 0 에서 접힌 높이까지 올라온다 (M01)', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapDetailPanel(onClose: () {}, child: const Text('본문')),
        ),
      ),
    );
    final peek = 844 * kSheetPeekRatio;
    double top() => detailPanelTop.value;
    await tester.pump(); // 첫 프레임 뒤에 올라오기 시작
    await tester.pump(const Duration(milliseconds: 100));
    expect(top(), greaterThan(844 - peek), reason: '아직 올라오는 중');
    await tester.pumpAndSettle();
    expect(top(), closeTo(844 - peek, 0.5));
  });

  testWidgets('위로 빠르게 튕기면 펼치고, 아래로 튕기면 접힌 뒤 한 번 더 튕기면 닫힌다 (M02)', (
    tester,
  ) async {
    var closed = 0;
    await _pump(tester, () => closed++);
    final handle = find.bySemanticsLabel('닫기');

    // 위치로는 접힘 쪽(120px)이어도 위로 튕기면 펼침
    await tester.fling(handle, const Offset(0, -120), 1500);
    await tester.pumpAndSettle();
    expect(detailPanelTop.value, closeTo(844 * 0.1, 0.5));

    // 위치로는 펼침 쪽이어도 아래로 튕기면 접힘(닫히지 않음)
    await tester.fling(handle, const Offset(0, 120), 1500);
    await tester.pumpAndSettle();
    expect(detailPanelTop.value, closeTo(844 * (1 - kSheetPeekRatio), 0.5));
    expect(closed, 0);

    // 위치로는 접힘에 남을 만큼(120px)이어도, 접힌 데서 아래로 튕기면 닫힘
    await tester.fling(handle, const Offset(0, 120), 1500);
    await tester.pumpAndSettle();
    expect(closed, 1);
    expect(kSheetFlingVelocity, 800.0);
  });

  // 웹 .sheet-content-wrapper 처럼 접힌 상태에서도 본문을 쓸어 올려 아래를 본다.
  testWidgets('접힌 상태에서도 본문이 스크롤된다', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MapDetailPanel(
            onClose: () {},
            child: const Column(
              children: [SizedBox(height: 900), Text('맨 아래')],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final scroll = tester.widget<SingleChildScrollView>(
      find.byType(SingleChildScrollView),
    );
    final before = scroll.controller!.offset;
    await tester.drag(
      find.byType(SingleChildScrollView),
      const Offset(0, -200),
    );
    await tester.pumpAndSettle();
    expect(scroll.controller!.offset, greaterThan(before));
  });

  testWidgets('끝까지 올린 뒤 더 당기면 고무줄처럼 버티고, 놓으면 돌아온다', (tester) async {
    await _pump(tester, () {});
    final handle = find.bySemanticsLabel('닫기');
    await tester.fling(handle, const Offset(0, -120), 1500);
    await tester.pumpAndSettle();
    final g = await tester.startGesture(tester.getCenter(handle));
    await g.moveBy(const Offset(0, -20));
    await g.moveBy(const Offset(0, -60));
    await tester.pump();
    final over = 844 * 0.1 - detailPanelTop.value;
    expect(over, inExclusiveRange(5, 60));
    expect(over, lessThanOrEqualTo(kSheetStretch));
    await tester.pump(const Duration(milliseconds: 200));
    await g.up();
    await tester.pumpAndSettle();
    expect(detailPanelTop.value, closeTo(844 * 0.1, 0.5));
  });

  testWidgets('던지면 살짝 넘쳤다 돌아오고, 살살 놓으면 넘치지 않는다', (tester) async {
    await _pump(tester, () {});
    final handle = find.bySemanticsLabel('닫기');
    Future<double> highest() async {
      var top = 844.0;
      for (var i = 0; i < 60; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        if (detailPanelTop.value < top) top = detailPanelTop.value;
      }
      return top;
    }

    await tester.fling(handle, const Offset(0, -120), 2000);
    expect(await highest(), lessThan(844 * 0.1 - 1));
    await tester.fling(handle, const Offset(0, 120), 1500);
    await tester.pumpAndSettle();
    await tester.timedDrag(
      handle,
      const Offset(0, -250),
      const Duration(seconds: 1),
    );
    expect(await highest(), greaterThan(844 * 0.1 - 0.5));
  });

  testWidgets('닫히며 내려가는 시트를 다시 잡으면 닫히지 않는다', (tester) async {
    var closed = 0;
    await _pump(tester, () => closed++);
    final handle = find.bySemanticsLabel('닫기');
    await tester.fling(handle, const Offset(0, 40), 1200);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 32));
    final mid = detailPanelTop.value;
    expect(mid, greaterThan(844 * (1 - kSheetPeekRatio)));
    final g = await tester.startGesture(tester.getCenter(handle));
    await tester.pump(const Duration(milliseconds: 300));
    expect(detailPanelTop.value, closeTo(mid, 25), reason: '잡힌 자리에 멈춰 있다');
    await g.moveBy(const Offset(0, -30));
    await g.moveBy(const Offset(0, -120));
    await tester.pump(const Duration(milliseconds: 200));
    await g.up();
    await tester.pumpAndSettle();
    expect(closed, 0);
    expect(detailPanelTop.value, closeTo(844 * (1 - kSheetPeekRatio), 0.5));
  });

  testWidgets('단계에 붙을 때만 진동을 부탁한다 — 세기는 휴대폰 설정이 정한다', (tester) async {
    final calls = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (c) async {
        if (c.method == 'HapticFeedback.vibrate') calls.add(c.arguments);
        return null;
      },
    );
    await _pump(tester, () {});
    final handle = find.bySemanticsLabel('닫기');
    await tester.tap(handle, warnIfMissed: false);
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.fling(handle, const Offset(0, -120), 1500);
    await tester.pumpAndSettle();
    expect(calls, ['HapticFeedbackType.selectionClick']);
  });
}
