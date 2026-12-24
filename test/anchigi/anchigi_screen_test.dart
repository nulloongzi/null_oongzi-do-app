// 화면 렌더링 검증 — 4탭이 뜨고, 온보딩 → 명단 추가 → 뽑기 → 확정이 이어지는지.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/screens/anchigi_screen.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/theme.dart';
import 'package:nulloongzido/widgets/anchigi/anchigi_court.dart';
import 'package:nulloongzido/widgets/anchigi/anchigi_help_tab.dart';
import 'package:nulloongzido/widgets/anchigi/anchigi_record_table.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app() => MaterialApp(theme: AppTheme.light, home: const AnchigiScreen());

/// 전 자리 가능한 선수 n명을 저장소에 미리 넣어 둔다.
/// (자리를 안 고르면 '어디든'이라 배치는 되지만, 티어별 동작을 보려면 명시가 낫다)
void seedRoster(int n) {
  final players = [
    for (var i = 0; i < n; i++)
      {
        'id': 'p$i',
        'name': '선수$i',
        'tier': {
          'S': 'main',
          'OP': 'main',
          'OH': 'main',
          'MB': 'main',
          'Li': 'main',
        },
        'here': true,
        'leave': null,
      },
  ];
  SharedPreferences.setMockInitialValues({
    'anchigi.players.v1': jsonEncode(players),
  });
}

/// 뽑는 동안 진행 표시기가 계속 돌아 pumpAndSettle이 정착하지 못한다.
/// 조건이 나타날 때까지만 프레임을 굴린다.
/// 솔버는 compute()로 별도 아이솔레이트에서 도는데 tester.pump()는 가상 시간만
/// 흘리므로, runAsync로 실제 시간을 줘야 결과가 돌아온다.
Future<void> pumpUntil(
  WidgetTester tester,
  Finder finder, {
  int maxTries = 200,
}) async {
  for (var i = 0; i < maxTries; i++) {
    if (finder.evaluate().isNotEmpty) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
  fail('기다린 위젯이 나타나지 않음: $finder');
}

/// 뽑기 버튼을 누르고 결과가 나올 때까지 기다린다.
Future<void> drawAndWait(WidgetTester tester) async {
  await tester.tap(find.textContaining(t('ag_draw_btn')));
  await pumpUntil(tester, find.text(t('ag_confirm_next')));
  await tester.pumpAndSettle();
}

/// 명단 탭에서 사람 한 명 추가.
Future<void> addPlayer(WidgetTester tester, String name) async {
  await tester.enterText(find.byType(TextField).first, name);
  await tester.tap(find.widgetWithText(ElevatedButton, t('ag_add_btn')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    appLang.value = 'ko';
  });

  // 탭 4개가 각자 ListView를 가져 스크롤 대상을 특정하기 어렵다.
  // 뷰포트를 길게 잡아 내용이 한 화면에 들어오게 한다.
  setUpAll(() {
    final view = TestWidgetsFlutterBinding.ensureInitialized()
        .platformDispatcher
        .views
        .first;
    view.physicalSize = const Size(1200, 4000);
    view.devicePixelRatio = 1.0;
  });

  testWidgets('4개 탭이 모두 뜬다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text(t('ag_tab_lineup')), findsOneWidget);
    expect(find.text(t('ag_tab_roster')), findsOneWidget);
    expect(find.text(t('ag_tab_record')), findsOneWidget);
    expect(find.text(t('ag_tab_help')), findsOneWidget);
  });

  testWidgets('명단이 비면 온보딩만 보인다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.text(t('ag_intro_title')), findsOneWidget);
    expect(find.text(t('ag_intro_go')), findsOneWidget);
    // 설정 카드는 아직 없어야 한다.
    expect(find.text(t('ag_card_settings')), findsNothing);
  });

  testWidgets('온보딩 버튼이 명단 탭으로 보낸다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_intro_go')));
    await tester.pumpAndSettle();

    expect(find.text(t('ag_add_person')), findsOneWidget);
  });

  testWidgets('명단에 사람을 추가하면 목록에 나타난다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();

    await addPlayer(tester, '홍길동');
    expect(find.text('홍길동'), findsOneWidget);
    expect(find.text(t('ag_roster_empty')), findsNothing);
  });

  testWidgets('명단이 생기면 배치 탭에 설정과 뽑기 버튼이 나온다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();
    await addPlayer(tester, '홍길동');

    await tester.tap(find.text(t('ag_tab_lineup')));
    await tester.pumpAndSettle();

    expect(find.text(t('ag_card_time')), findsOneWidget);
    expect(find.text(t('ag_card_settings')), findsOneWidget);
    expect(find.textContaining(t('ag_draw_btn')), findsOneWidget);
  });

  testWidgets('인원이 부족하면 진단 메시지가 보인다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();
    await addPlayer(tester, '홍길동');

    await tester.tap(find.text(t('ag_tab_lineup')));
    await tester.pumpAndSettle();

    // 1명뿐이므로 '몇 명 부족' 안내가 떠야 한다.
    expect(find.textContaining('부족'), findsOneWidget);
  });

  testWidgets('12명이면 뽑기가 되고 결과·확정 버튼이 나온다', (tester) async {
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    // 12명이면 배치 가능 — 진단 메시지가 없어야 한다.
    expect(find.textContaining('부족'), findsNothing);
    expect(find.textContaining('전용이'), findsNothing);

    await drawAndWait(tester);

    expect(find.text(t('ag_timeline')), findsOneWidget);
    expect(find.text(t('ag_confirm_next')), findsOneWidget);
    expect(find.textContaining(t('ag_again')), findsOneWidget);
    // 코트는 한 경기씩 본다 — 경기 탭 셋에 코트는 하나.
    expect(find.byType(AnchigiCourt), findsOneWidget);
    expect(find.textContaining('1${t('ag_game_word')}'), findsWidgets);
    expect(find.textContaining('3${t('ag_game_word')}'), findsWidgets);
  });

  testWidgets('경기 탭을 누르면 그 경기 코트로 바뀐다', (tester) async {
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await drawAndWait(tester);

    // 2경기 탭으로.
    await tester.tap(find.text('2${t('ag_game_word')}').last);
    await tester.pumpAndSettle();
    expect(find.byType(AnchigiCourt), findsOneWidget);
  });

  testWidgets('간단히 보기는 세 경기를 한눈에 둔다', (tester) async {
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await drawAndWait(tester);

    await tester.tap(find.text(t('ag_compact_list')));
    await tester.pumpAndSettle();
    expect(find.byType(AnchigiLineupList), findsNWidgets(3));
    expect(find.byType(AnchigiCourt), findsNothing);
  });

  testWidgets('확정하면 라운드가 넘어가고 기록에 쌓인다', (tester) async {
    seedRoster(13);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    expect(find.textContaining('🎲 1R'), findsOneWidget);

    await drawAndWait(tester);
    await tester.tap(find.text(t('ag_confirm_next')));
    await tester.pumpAndSettle();

    // 다음 라운드로 넘어가고 결과는 사라진다.
    expect(find.textContaining('🎲 2R'), findsOneWidget);
    expect(find.text(t('ag_confirm_next')), findsNothing);
    expect(find.text(t('ag_past_title')), findsNothing);
    expect(find.textContaining(t('ag_past_title')), findsOneWidget);

    // 기록 탭에 누적이 보인다.
    await tester.tap(find.text(t('ag_tab_record')));
    await tester.pumpAndSettle();
    expect(find.text(t('ag_stat_empty')), findsNothing);
    expect(find.text('선수0'), findsOneWidget);
  });

  testWidgets('설정을 바꾸면 뽑아둔 결과가 사라진다', (tester) async {
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await drawAndWait(tester);
    expect(find.text(t('ag_confirm_next')), findsOneWidget);

    // 결과가 있으면 설정 카드가 접혀 있으므로 펼쳐서 바꾼다.
    await tester.tap(find.text(t('ag_card_settings')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_prio_variety')));
    await tester.pumpAndSettle();

    expect(find.text(t('ag_confirm_next')), findsNothing);
  });

  testWidgets('9인제로 바꾸면 포메이션 자리로 바뀐다', (tester) async {
    seedRoster(18);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_sport_v9')));
    await tester.pumpAndSettle();
    // 포메이션 셋이 다 보인다(속공 1 · 2 · 3).
    expect(find.text(t('ag_tpl_q1')), findsOneWidget);
    expect(find.text(t('ag_tpl_q2')), findsOneWidget);
    expect(find.text(t('ag_tpl_q3')), findsOneWidget);

    await drawAndWait(tester);
    // 9인제 자리 이름이 코트에 보인다.
    expect(find.text(t('ag_seat_s9')), findsWidgets);
    // 빈 자리 없이 다 찼다.
    expect(find.textContaining('(${t('ag_need_label')})'), findsNothing);
  });

  testWidgets('6인제 6-2 로 바꾸면 코트에 세터가 둘', (tester) async {
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_tactic_62')));
    await tester.pumpAndSettle();
    await drawAndWait(tester);

    // 전위 세터는 '존 4 · S · OP' 로 표시된다.
    expect(find.textContaining(t('ag_seat_s_front')), findsWidgets);
  });

  testWidgets('인원이 모자라도 뽑히고 빈 자리가 (필요)로 보인다', (tester) async {
    seedRoster(9);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    // 막지 않고 안내만 띄운다.
    expect(find.textContaining(t('ag_shortage_note')), findsOneWidget);

    await drawAndWait(tester);
    expect(find.textContaining('(${t('ag_need_label')})'), findsWidgets);
    expect(find.textContaining(t('ag_needs_title')), findsWidgets);
  });

  testWidgets('간단히 보기로 바꾸면 코트 대신 목록이 나온다', (tester) async {
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await drawAndWait(tester);

    expect(find.byType(AnchigiCourt), findsWidgets);
    await tester.tap(find.text(t('ag_compact_list')));
    await tester.pumpAndSettle();
    expect(find.byType(AnchigiCourt), findsNothing);
    expect(find.byType(AnchigiLineupList), findsWidgets);
  });

  testWidgets('명단에서 자리를 고르고 고정할 수 있다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();

    await addPlayer(tester, '누룽');
    // 자리를 안 골랐으니 '어디든'.
    expect(find.text(t('ag_flex_badge')), findsOneWidget);

    // 명단 행의 세터 칩을 눌러 주 자리로(추가 폼 칩이 아니라 첫 번째).
    await tester.tap(find.text(t('ag_posx_S')).first);
    await tester.pumpAndSettle();
    expect(find.text(t('ag_flex_badge')), findsNothing);

    // 더보기에서 고정하면 이름 옆에 📌 가 붙는다.
    expect(find.text('📌'), findsNothing);
    await tester.tap(find.byTooltip(t('ag_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Switch).first);
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text('📌'), findsOneWidget);
  });

  testWidgets('6인제 자리 칩은 한국어에서도 공식 약어', (tester) async {
    seedRoster(1);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();

    for (final x in ['S', 'OP', 'OH', 'MB', 'Lib']) {
      expect(find.text(x), findsWidgets);
    }
    expect(find.textContaining('센터'), findsNothing);
    expect(find.textContaining('리베로'), findsNothing);
  });

  testWidgets('✎ 로 이름을 바꿀 수 있다', (tester) async {
    seedRoster(1);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip(t('ag_more')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t('ag_rename_title')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '누룽이');
    await tester.tap(find.text(t('ag_day_save')));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();

    expect(find.text('누룽이'), findsOneWidget);
    expect(find.text('선수0'), findsNothing);
  });

  testWidgets('성별은 추가 기능에서 켜야 보인다', (tester) async {
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();
    expect(find.text(t('ag_g_none')), findsNothing);

    await tester.tap(find.text(t('ag_tab_lineup')));
    await tester.pumpAndSettle();
    expect(find.text(t('ag_gk_title')), findsNothing);
    await tester.tap(find.text(t('ag_extra_title')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_tags_btn')));
    await tester.pumpAndSettle();
    expect(find.text(t('ag_gk_title')), findsOneWidget);
    final first = '1${t('ag_game_word')} · ';
    await tester.tap(find.text('$first${t('ag_gk_mix')}'));
    await tester.pumpAndSettle();
    expect(find.text('$first${t('ag_gk_m')}'), findsOneWidget);

    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip(t('ag_more')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('–'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(find.text(t('ag_g_m')), findsOneWidget);
  });

  testWidgets('뽑은 배치에서 두 사람을 눌러 바꾸고 되돌린다', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    addTearDown(tester.view.reset);
    seedRoster(15);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await drawAndWait(tester);

    List<String> names() {
      final g = tester.widget<AnchigiCourt>(find.byType(AnchigiCourt)).game;
      return [for (final tm in g.teams) ...tm.map((x) => x.name)];
    }

    final before = names();
    await tester.tap(find.byTooltip(t('ag_edit_btn')));
    await tester.pumpAndSettle();
    expect(find.text(t('ag_edit_hint')), findsOneWidget);
    Finder seat(String n) =>
        find.descendant(of: find.byType(AnchigiCourt), matching: find.text(n));
    await tester.tap(seat(before.first));
    await tester.pumpAndSettle();
    await tester.tap(seat(before.last));
    await tester.pumpAndSettle();
    expect((names().first, names().last), (before.last, before.first));
    expect(find.text('✎ ${t('ag_edit_tag')}'), findsOneWidget);

    await tester.tap(find.byTooltip(t('ag_edit_undo')));
    await tester.pumpAndSettle();
    expect(names(), before);
    await tester.tap(find.byTooltip(t('ag_edit_done')));
    await tester.pumpAndSettle();
    expect(find.text(t('ag_edit_hint')), findsNothing);
  });

  testWidgets('9인제 자유 편성에서만 팀 인원을 고른다', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    addTearDown(tester.view.reset);
    seedRoster(12);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.text(t('ag_tsize_title')), findsNothing);
    await tester.tap(find.text(t('ag_sport_v9')).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_mode_free')).first);
    await tester.pumpAndSettle();
    expect(find.text(t('ag_tsize_title')), findsOneWidget);
    await tester.tap(find.text('7').first);
    await tester.pumpAndSettle();
    expect(find.textContaining('7:9'), findsOneWidget);
  });

  testWidgets('예전 명단은 날짜 미정으로 열리고 날짜 막대에 인원이 보인다', (tester) async {
    seedRoster(3);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    expect(find.textContaining(t('ag_day_undated')), findsOneWidget);
    expect(find.textContaining('${t('ag_day_undated')} · 3'), findsOneWidget);
    expect(find.byTooltip(t('ag_day_new_title')), findsOneWidget);
  });

  testWidgets('기록 탭은 확정 전에는 비어 있다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_tab_record')));
    await tester.pumpAndSettle();

    expect(find.text(t('ag_stat_empty')), findsOneWidget);
  });

  testWidgets('설명 탭이 내용을 보여준다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.text(t('ag_tab_help')));
    await tester.pumpAndSettle();

    expect(find.text(t('ag_help_h1')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text(t('ag_help_h3')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(AnchigiHelpTab),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    expect(find.text(t('ag_help_h3')), findsOneWidget);
  });

  testWidgets('영어로 바꾸면 탭 이름이 번역된다', (tester) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    // 화면 안 EN/KO 버튼으로 전환 — 라우트가 직접 appLang을 구독해야 반영된다.
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();

    expect(find.text('Lineup'), findsWidgets);
    expect(find.text('Roster'), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
    expect(find.text('Help'), findsOneWidget);
  });

  testWidgets('하루치를 뽑으면 다음 라운드가 접혀 있고, 확정하면 바로 이어진다', (tester) async {
    // 대기 · 주의 줄 수가 뽑을 때마다 달라 카드 높이가 바뀐다. 마지막 라운드 카드가
    // 화면 밖으로 밀리면 못 찾으니 넉넉히 길게.
    tester.view.physicalSize = const Size(1080, 9000);
    addTearDown(tester.view.reset);
    seedRoster(18);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    // 기본 시간표(14:00~17:00 · 휴식 10분)는 세 라운드.
    await tester.tap(find.textContaining('(1R~3R)'));
    await pumpUntil(tester, find.text(t('ag_confirm_next')), maxTries: 800);
    await tester.pumpAndSettle();
    expect(find.text('2R 배치'), findsOneWidget);
    expect(find.text('3R 배치'), findsOneWidget);
    expect(find.textContaining('1R~3R · 연속 휴식'), findsOneWidget);

    await tester.tap(find.text(t('ag_confirm_next')));
    await tester.pumpAndSettle();
    expect(find.textContaining('2R 배치 완료'), findsOneWidget);
    expect(find.textContaining('2R~3R · 연속 휴식'), findsOneWidget);
  });

  testWidgets('이미지로 저장 · 사람 바꾸기는 좁은 폰이나 큰 글자에서도 한 줄이고, 코트 칸도 안 잘린다', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    seedRoster(18);
    tester.view.physicalSize = const Size(412, 3000);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await drawAndWait(tester);
    final save = find.byTooltip(t('ag_img_btn'));
    final edit = find.byTooltip(t('ag_edit_btn'));
    for (final (width, scale) in [(412.0, 1.0), (360.0, 1.0), (360.0, 1.3)]) {
      tester.view.physicalSize = Size(width, 3000);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      final a = tester.getCenter(save), b = tester.getCenter(edit);
      expect(a.dy, moreOrLessEquals(b.dy, epsilon: 1), reason: '$width');
      expect(a.dx, greaterThan(b.dx));
    }
    // 명단 줄과 기록 누적표도 같은 조건(360 · 큰 글자)에서 넘치지 않는다.
    await tester.tap(find.text(t('ag_confirm_next')));
    await tester.pumpAndSettle();
    for (final tab in ['ag_tab_roster', 'ag_tab_record']) {
      await tester.tap(find.text(t(tab)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }
  });

  testWidgets('늦게 오는 사람의 도착 시각을 정하고 지운다', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    addTearDown(tester.view.reset);
    seedRoster(1);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_tab_roster')));
    await tester.pumpAndSettle();

    final clock = find.byTooltip(t('ag_time_title'));
    Future<void> tap(Finder f) async {
      await tester.tap(f);
      await tester.pumpAndSettle();
    }

    // 시계 하나에서 도착과 퇴장을 정하고, 명단에는 '15:00~17:00' 처럼 물결표로 구분한다.
    await tap(clock);
    await tap(find.text(t('ag_come_clear')));
    await tap(find.text('OK').hitTestable());
    await tap(find.text(t('ag_time_done')));
    expect(find.text('15:00~'), findsOneWidget);

    await tap(clock);
    await tap(find.text(t('ag_leave_clear')));
    await tap(find.text('OK').hitTestable());
    await tap(find.text(t('ag_time_done')));
    expect(find.text('15:00~17:00'), findsOneWidget);

    await tap(clock);
    await tap(find.byTooltip(t('ag_come_clear')));
    await tap(find.text(t('ag_time_done')));
    expect(find.text('~17:00'), findsOneWidget);

    await tap(clock);
    await tap(find.byTooltip(t('ag_leave_clear')));
    await tap(find.text(t('ag_time_done')));
    expect(find.textContaining('~'), findsNothing);
  });

  testWidgets('기록 탭 누적표는 경기마다 자리와 휴식을 보여준다', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    seedRoster(13);
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();
    await drawAndWait(tester);
    await tester.tap(find.text(t('ag_confirm_next')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(t('ag_tab_record')));
    await tester.pumpAndSettle();
    final table = find.byType(AnchigiRecordTable);
    for (final g in ['1-1', '1-2', '1-3']) {
      expect(
        find.descendant(of: table, matching: find.text(g)),
        findsOneWidget,
      );
    }
    // 13명이 12자리에 서니 경기마다 한 명씩, 모두 세 번 쉰다.
    expect(
      find.descendant(of: table, matching: find.text(t('ag_img_rest'))),
      findsNWidgets(3),
    );
    expect(find.byTooltip(t('ag_img_btn')), findsOneWidget);
  });
}
