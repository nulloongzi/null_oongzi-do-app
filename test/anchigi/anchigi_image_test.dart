// 안치기 '이미지로 저장' — 누적표 계산(웹 tests/anchigi-image.test.js 와 같은 예)과 그림이 실제로 그려지는지.
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/anchigi/anchigi_player.dart';
import 'package:nulloongzido/models/anchigi/anchigi_round.dart';
import 'package:nulloongzido/models/anchigi/anchigi_schedule.dart';
import 'package:nulloongzido/services/anchigi/anchigi_summary.dart';
import 'package:nulloongzido/services/i18n.dart';
import 'package:nulloongzido/theme.dart';
import 'package:nulloongzido/widgets/anchigi/anchigi_image.dart';
import 'package:nulloongzido/widgets/anchigi/anchigi_image_dialog.dart';

SlotAssign _p(String id, String pos, [int zone = 0]) =>
    SlotAssign(id: id, name: id.toUpperCase(), pos: pos, zone: zone);
PlayerRef _b(String id) => PlayerRef(id: id, name: id.toUpperCase());
GameResult _g(List<List<SlotAssign>> teams, List<PlayerRef> bench) =>
    GameResult(
      teams: teams,
      names: const ['A', 'B'],
      bench: bench,
      cost: 0,
      fitGap: 0,
      nonMain: const [0, 0],
    );

final _rounds = <ImageRound>[
  (
    round: 1,
    sport: 'v6',
    games: [
      _g(
        [
          [_p('a', 'S'), _p('b', 'OH')],
          [_p('c', 'S'), _p('d', 'OH')],
        ],
        [_b('e')],
      ),
      _g(
        [
          [_p('a', 'OH'), _p('b', 'S')],
          [_p('c', 'S'), const SlotAssign.needed('OH')],
        ],
        [_b('d'), _b('e')],
      ),
    ],
  ),
  (
    round: 2,
    sport: 'v6',
    games: [
      _g(
        [
          [_p('e', 'S'), _p('x', 'OH')],
          [_p('b', 'S'), _p('a', 'OH')],
        ],
        [_b('c'), _b('d')],
      ),
    ],
  ),
];

AnchigiImageData _data() => AnchigiImageData(
  rounds: _rounds,
  players: [
    for (final id in ['a', 'b', 'c', 'd', 'e', 'z'])
      AnchigiPlayer(id: id, name: '새$id'),
  ],
  schedule: AnchigiSchedule(),
  nGames: 2,
  day: '12월 26일 (토)',
  fileBase: 'anchigi-2026-12-26',
);

void main() {
  setUp(() => appLang.value = 'ko');

  group('누적표', () {
    final sum = summarizeRounds(_rounds, [
      for (final id in ['a', 'b', 'c', 'd', 'e', 'z'])
        PlayerRef(id: id, name: '새$id'),
    ]);
    SummaryRow? row(String id) => sum.rows.where((r) => r.id == id).firstOrNull;

    test('경기 칸은 라운드-경기 순서', () {
      expect(sum.cols, [
        (round: 1, game: 1),
        (round: 1, game: 2),
        (round: 2, game: 1),
      ]);
    });

    test('출전 · 대기 · 자리별 횟수', () {
      expect(row('a')!.cells, ['S', 'OH', 'OH']);
      expect((row('a')!.play, row('a')!.bench), (3, 0));
      expect(row('a')!.pos, {'S': 1, 'OH': 2});
      expect(row('d')!.cells, ['OH', 'rest', 'rest']);
    });

    test('이름은 지금 명단, 지운 사람은 기록의 이름, 안 온 사람은 뺀다', () {
      expect(row('a')!.name, '새a');
      expect(row('x')!.name, 'X');
      expect(row('z'), isNull);
    });

    test('늦게 온 사람은 첫 경기 전이 대기가 아니라 빈칸', () {
      expect(row('x')!.cells, ['', '', 'OH']);
      expect((row('x')!.from, row('x')!.bench), (2, 0));
    });

    test('두 경기 연속 쉰 사람 · 같은 팀 짝', () {
      expect(sum.restTwice, 2);
      expect(sum.pairs, (made: 3, all: 15, top: 3, topPairs: 1));
    });

    test('팀당 인원: 다 같을 때만 숫자', () {
      expect(commonTeamSize([_rounds[1]]), 2);
      expect(commonTeamSize(_rounds), 0);
    });
  });

  testWidgets('누적표 한 장 + 라운드마다 한 장 — 한국어 · 영어', (tester) async {
    for (final lang in ['ko', 'en']) {
      appLang.value = lang;
      await tester.runAsync(() async {
        final shots = await renderAnchigiImages(_data());
        expect(shots.map((s) => s.name), [
          'anchigi-2026-12-26-table',
          'anchigi-2026-12-26-1R',
          'anchigi-2026-12-26-2R',
        ]);
        final codec = await ui.instantiateImageCodec(shots[1].png);
        final img = (await codec.getNextFrame()).image;
        expect(img.width, 1620); // 1080 × 1.5
        expect(img.height, greaterThan(img.width)); // 경기를 세로로 쌓는다
      });
    }
  });

  Future<void> openDialog(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light,
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showDialog<void>(
              context: context,
              builder: (_) => AnchigiImageDialog(data: _data()),
            ),
            child: const Text('열기'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pump();
    expect(find.text(t('ag_img_making')), findsOneWidget);
    for (var i = 0; i < 200 && find.text('2R').evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump();
    }
  }

  testWidgets('그림 창: 고르는 줄과 버튼이 나오고 닫힌다', (tester) async {
    await openDialog(tester);
    expect(find.text(t('ag_img_table')), findsOneWidget);
    expect(find.text('3장 모두 저장'), findsOneWidget);
    expect(find.text('공유하기'), findsOneWidget);
    expect(find.text(t('ag_img_save_one')), findsOneWidget);
    await tester.tap(find.text('1R'));
    await tester.pump();
    expect(tester.takeException(), isNull);
    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();
    expect(find.byType(AnchigiImageDialog), findsNothing);
  });

  group('모두 갤러리에 저장', () {
    /// 갤러리 흉내. [room] 장까지만 받고 그 뒤로는 실패한다.
    List<String> fakeGallery(
      WidgetTester tester, {
      bool access = true,
      int room = 99,
    }) {
      final saved = <String>[];
      final m = tester.binding.defaultBinaryMessenger;
      const gal = MethodChannel('gal'),
          own = MethodChannel('nulloongzido/gallery');
      m.setMockMethodCallHandler(gal, (c) async {
        if (c.method == 'hasAccess' || c.method == 'requestAccess') {
          return access;
        }
        throw PlatformException(code: 'UNEXPECTED');
      });
      m.setMockMethodCallHandler(own, (c) async {
        if (saved.length >= room) return false;
        saved.add((c.arguments as Map)['name'] as String);
        return true;
      });
      addTearDown(() {
        m.setMockMethodCallHandler(gal, null);
        m.setMockMethodCallHandler(own, null);
      });
      return saved;
    }

    Future<void> saveAll(WidgetTester tester) async {
      await openDialog(tester);
      await tester.tap(find.text('3장 모두 저장'));
      await tester.pumpAndSettle();
    }

    testWidgets('세 장이 차례대로 들어가고 몇 장인지 알려 준다', (tester) async {
      final saved = fakeGallery(tester);
      await saveAll(tester);
      expect(saved, [
        'anchigi-2026-12-26-table',
        'anchigi-2026-12-26-1R',
        'anchigi-2026-12-26-2R',
      ]);
      expect(find.text('3장을 갤러리에 저장했어요'), findsOneWidget);
    });

    testWidgets('하다가 막히면 저장한 장수를 알려 준다', (tester) async {
      final saved = fakeGallery(tester, room: 2);
      await saveAll(tester);
      expect(saved.length, 2);
      expect(find.textContaining('3장 가운데 2장만'), findsOneWidget);
    });

    testWidgets('사진 권한이 없으면 저장하지 않고 알려 준다', (tester) async {
      final saved = fakeGallery(tester, access: false);
      await saveAll(tester);
      expect(saved, isEmpty);
      expect(find.text(t('frame_denied')), findsOneWidget);
    });
  });
}
