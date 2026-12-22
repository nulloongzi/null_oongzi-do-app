// 로그인은 화면을 갈아끼우지 않고 지금 화면 위에 카드로 뜬다(웹 #profileOverlay 와 같음).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/screens/login_screen.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    appLang.value = 'ko';
    SharedPreferences.setMockInitialValues({});
  });

  for (final scale in [1.0, 1.3]) {
    testWidgets('뒤 화면이 남고, 바깥을 누르면 닫힌다 · 글자 x$scale', (tester) async {
      tester.view.physicalSize = const Size(360, 664);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Object? result = 'none';
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async =>
                    result = await openLogin(context, hint: '왜 로그인하는지'),
                child: const Text('쓰던 폼'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('쓰던 폼'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('쓰던 폼'), findsOneWidget, reason: '뒤 화면이 그대로');
      expect(find.text('왜 로그인하는지', findRichText: true), findsOneWidget);
      expect(find.text(t('login_google')), findsOneWidget);
      expect(find.text(t('sign_in')), findsOneWidget);

      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text(t('login_google')), findsNothing);
      expect(result, isNull);
    });
  }
}
