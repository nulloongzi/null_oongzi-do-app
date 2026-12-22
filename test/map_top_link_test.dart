import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/widgets/map_top_link.dart';

void main() {
  testWidgets('탭 줄 링크 — 이름이 읽히고, 40 크기, 누르면 열린다', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: MapTopLink(
            label: '누룽지도 인스타그램',
            onTap: () => taps++,
            child: const InstaGlyph(),
          ),
        ),
      ),
    );
    expect(find.bySemanticsLabel('누룽지도 인스타그램'), findsOneWidget);
    expect(tester.getSize(find.byType(MapTopLink)), const Size(40, 40));
    await tester.tap(find.byType(MapTopLink));
    await tester.pumpAndSettle();
    expect(taps, 1);
    semantics.dispose();
  });
}
