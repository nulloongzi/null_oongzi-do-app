// 자판이 내려간 뒤 자판 높이가 남아도 폼 시트가 잘리지 않는다
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/widgets/app_sheet.dart';
import 'package:nulloongzido/widgets/form_parts.dart';
import 'package:nulloongzido/widgets/keyboard_inset_guard.dart';

Future<void> _openSheet(WidgetTester tester) async {
  tester.view.physicalSize = const Size(360 * 3, 834 * 3);
  tester.view.devicePixelRatio = 3;
  tester.view.viewPadding = const FakeViewPadding(bottom: 24 * 3);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      builder: (_, child) => KeyboardInsetGuard(child: child!),
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showAppSheet<void>(
            context,
            child: FormSheetBody(
              title: '팀 등록하기',
              children: [
                const TextField(),
                for (var i = 0; i < 20; i++)
                  SizedBox(height: 60, child: Text('$i')),
              ],
            ),
          ),
          child: const Text('open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

double _formBottom(WidgetTester tester) =>
    tester.getRect(find.byType(SingleChildScrollView)).bottom;

void main() {
  testWidgets('글을 쓰지 않을 때 남은 자판 높이는 비우지 않는다', (tester) async {
    await _openSheet(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: 357 * 3);
    await tester.pumpAndSettle();
    expect(_formBottom(tester), 834);
  });

  testWidgets('글을 쓰는 동안에는 자판 위로 올리고, 칸을 벗어나면 다시 채운다', (tester) async {
    await _openSheet(tester);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 357 * 3);
    await tester.pumpAndSettle();
    expect(_formBottom(tester), 834 - 357);

    FocusManager.instance.primaryFocus!.unfocus();
    await tester.pumpAndSettle();
    expect(_formBottom(tester), 834);
  });

  testWidgets('쓰다가 바깥을 눌러 닫고 다시 열어도 시트가 끝까지 찬다', (tester) async {
    await _openSheet(tester);
    await tester.tap(find.byType(TextField));
    tester.view.viewInsets = const FakeViewPadding(bottom: 357 * 3);
    await tester.pumpAndSettle();

    await tester.tapAt(const Offset(180, 10)); // 시트 바깥. 자판 높이는 그대로 남는다
    await tester.pumpAndSettle();
    expect(find.byType(FormSheetBody), findsNothing);

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(_formBottom(tester), 834);
  });
}
