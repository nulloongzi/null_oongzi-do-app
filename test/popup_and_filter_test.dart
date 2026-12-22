// 버튼에서 나오는 팝업(M05) · 검색 창 안의 조건 칸
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/services/club_filter.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/widgets/center_popup.dart';
import 'package:nulloongzido/widgets/filter_fields.dart';
import 'package:nulloongzido/widgets/map_top_bar.dart';

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('팝업은 누른 버튼에서 커지며 나오고, 그 버튼으로 돌아간다', (tester) async {
    _phone(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Stack(
            children: [
              Positioned(
                key: lunchboxFabKey,
                left: 15,
                bottom: 95,
                child: TextButton(
                  onPressed: () => showFromButton(
                    context,
                    label: 'x',
                    popup: CenterPopup(
                      from: lunchboxFabKey,
                      child: const SizedBox(
                        key: ValueKey('card'),
                        width: 300,
                        height: 400,
                      ),
                    ),
                  ),
                  child: const Text('🍱'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    final fab = tester.getCenter(find.byKey(lunchboxFabKey));
    final card = find.byKey(const ValueKey('card'));
    double away() => (tester.getRect(card).center - fab).distance;

    await tester.tap(find.text('🍱'));
    await tester.pump();
    expect(away(), lessThan(2));
    expect(tester.getRect(card).width, closeTo(36, 1));
    await tester.pumpAndSettle();
    expect(tester.getRect(card).center, const Offset(195, 422));
    expect(tester.getRect(card).width, 300);

    await tester.tapAt(const Offset(195, 20)); // 바깥
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 380));
    expect(away(), lessThan(120));
    await tester.pumpAndSettle();
    expect(card, findsNothing);
  });

  testWidgets('조건은 고르는 즉시 알리고, 창 안에 넘치지 않게 들어간다', (tester) async {
    _phone(tester);
    var f = const ClubFilter(keyword: '강남');
    var shown = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (_, set) => MapTopBar(
              open: TopPanel.search,
              onOpen: (_) {},
              stripOn: false,
              onStrip: (_) {},
              places: 0,
              strip: const SizedBox(),
              tabs: const SizedBox(width: 160, height: 40),
              searchDot: false,
              loading: false,
              panelBuilder: (_, p) => p != TopPanel.search
                  ? const SizedBox(height: 40)
                  : FilterFields(
                      filter: f,
                      count: 12,
                      onChanged: (v) => set(() => f = v),
                      onShow: () => shown++,
                    ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(i18nRegion('서울')));
    await tester.pumpAndSettle();
    expect(f.regions, {'서울'});
    expect(f.keyword, '강남', reason: '검색어는 그대로');
    await tester.tap(find.text(tf('fs_show', {'n': '12'})));
    expect(shown, 1);
    await tester.tap(find.text(t('filter_reset')));
    await tester.pumpAndSettle();
    expect(f.isEmpty, isTrue);
    await tester.pumpWidget(const SizedBox());
  });
}
