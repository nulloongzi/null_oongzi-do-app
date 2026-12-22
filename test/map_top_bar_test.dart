// 지도 위쪽 한 줄(MapTopBar) — 순서·크기, 띠 접기/펴기, 창은 한 번에 하나, 바깥을 눌러 닫기.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/widgets/guide_panel.dart';
import 'package:nulloongzido/widgets/map_top_bar.dart';

class _Host extends StatefulWidget {
  final int places;
  const _Host({this.places = 3});

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  TopPanel? open;
  bool strip = true;
  String tab = 'clubs';

  @override
  Widget build(BuildContext context) => MaterialApp(
    home: Scaffold(
      body: MapTopBar(
        open: open,
        onOpen: (p) => setState(() => open = p),
        stripOn: strip,
        onStrip: (v) => setState(() => strip = v),
        places: widget.places,
        strip: GestureDetector(
          onTap: () => setState(() => open = TopPanel.room),
          child: const Text('띠'),
        ),
        tabs: MapTabPill(tab: tab, onTab: (k) => setState(() => tab = k)),
        searchDot: true,
        panelBuilder: (_, p) => p == TopPanel.guide
            ? GuidePanel(onGuide: (_) {}, onInsta: () {})
            : SizedBox(height: 120, child: Text('창 ${p.name}')),
      ),
    ),
  );
}

Finder _icon(TopPanel p) => find.byKey(ValueKey('top_${p.name}'));
final _badge = find.byKey(const ValueKey('top_room_badge'));

double _opacityOf(WidgetTester tester, String text) => tester
    .widget<Opacity>(
      find.ancestor(of: find.text(text), matching: find.byType(Opacity)).first,
    )
    .opacity;

void main() {
  setUp(() => appLang.value = 'ko');

  Future<_HostState> pump(WidgetTester tester, {int places = 3}) async {
    tester.view.physicalSize = const Size(360, 664);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_Host(places: places));
    await tester.pumpAndSettle();
    return tester.state(find.byType(_Host));
  }

  testWidgets('왼쪽부터 고객센터·사용설명서·탭·자리·검색, 누르는 곳은 모두 44', (tester) async {
    await pump(tester);
    final xs = [
      tester.getCenter(_icon(TopPanel.help)).dx,
      tester.getCenter(_icon(TopPanel.guide)).dx,
      tester.getCenter(find.byType(MapTabPill)).dx,
      tester.getCenter(_icon(TopPanel.room)).dx,
      tester.getCenter(_icon(TopPanel.search)).dx,
    ];
    expect(xs, [32, 78, 180, 282, 328]);
    for (final p in TopPanel.values) {
      expect(tester.getSize(_icon(p)), const Size(44, 44));
    }
  });

  testWidgets('자리 띠는 처음부터 켜져 있고, 확성기로 접고 편다', (tester) async {
    await pump(tester);
    expect(_opacityOf(tester, '띠'), 1);
    expect(_badge, findsNothing);
    await tester.tap(_icon(TopPanel.room));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, '띠'), 0);
    expect(_badge, findsOneWidget);
    await tester.tap(_icon(TopPanel.room));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, '띠'), 1);
  });

  testWidgets('갈 곳이 없으면 띠도 배지도 없고, 확성기는 창을 연다', (tester) async {
    final host = await pump(tester, places: 0);
    expect(find.text('띠'), findsNothing);
    expect(_badge, findsNothing);
    await tester.tap(_icon(TopPanel.room));
    await tester.pumpAndSettle();
    expect(host.open, TopPanel.room);
    expect(_opacityOf(tester, '창 room'), 1);
  });

  testWidgets('창은 한 번에 하나, 닫으면 띠가 돌아온다', (tester) async {
    final host = await pump(tester);
    await tester.tap(_icon(TopPanel.help));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, '창 help'), 1);
    expect(_opacityOf(tester, '띠'), 0);
    await tester.tap(_icon(TopPanel.search));
    await tester.pumpAndSettle();
    expect(find.text('창 help'), findsNothing);
    expect(_opacityOf(tester, '창 search'), 1);
    await tester.tapAt(const Offset(180, 130)); // 창 안의 빈 곳
    await tester.pumpAndSettle();
    expect(host.open, TopPanel.search);
    await tester.tapAt(const Offset(180, 500)); // 바깥
    await tester.pumpAndSettle();
    expect(host.open, isNull);
    expect(find.text('창 search'), findsNothing);
    expect(_opacityOf(tester, '띠'), 1);
  });

  testWidgets('띠를 누르면 전체 목록 창으로 커진다', (tester) async {
    await pump(tester);
    await tester.tap(find.text('띠'));
    await tester.pumpAndSettle();
    expect(_opacityOf(tester, '창 room'), 1);
    expect(_opacityOf(tester, '띠'), 0);
  });

  testWidgets('움직임 줄이기면 바로 펴진다', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pump(tester);
    await tester.tap(_icon(TopPanel.help));
    await tester.pump();
    expect(_opacityOf(tester, '창 help'), 1);
  });

  testWidgets('사용설명서 — 세 칸에 16편이 한 번씩, 창은 아래 버튼을 가리지 않는다', (tester) async {
    await pump(tester);
    await tester.tap(_icon(TopPanel.guide));
    await tester.pumpAndSettle();
    final all = kGuideShelves.values.expand((l) => l).toList()..sort();
    expect(all, [for (final g in kGuides) g.no]);
    expect(
      tester.getBottomLeft(find.byType(GuidePanel)).dy,
      lessThanOrEqualTo(664 - 165),
    );
  });
}
