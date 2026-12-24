// 하루치 한꺼번에 뽑기 · 도착 시각 — 웹 tests/anchigi-solver.test.js 와 같은 예.
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/anchigi/anchigi_player.dart';
import 'package:nulloongzido/models/anchigi/anchigi_round.dart';
import 'package:nulloongzido/models/anchigi/anchigi_schedule.dart';
import 'package:nulloongzido/services/anchigi/anchigi_day_planner.dart';
import 'package:nulloongzido/services/anchigi/anchigi_solver.dart';
import 'package:nulloongzido/services/anchigi/anchigi_store.dart';
import 'package:nulloongzido/widgets/anchigi/anchigi_image.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 첫 자리가 주, 나머지는 가능.
const _pickup = [
  'S', 'S', 'S OH', 'OH', 'OH', 'OH', 'OH', 'OH', 'OH S OP MB Li', //
  'OH OP', 'OH OP MB', 'OP', 'OP', 'OP', 'MB', 'MB', 'MB', 'Li', 'Li', 'Li',
  'Li OP',
];

/// 21명 명단. 11번째는 15:00 에 온다.
List<AnchigiPlayer> pickup() => [
  for (var i = 0; i < _pickup.length; i++)
    AnchigiPlayer(
      id: 'p$i',
      name: 'P$i',
      tier: {
        for (final (k, q) in _pickup[i].split(' ').indexed)
          q: k == 0 ? 'main' : 'sub',
      },
      come: i == 10 ? '15:00' : null,
    ),
];

/// 14:00 시작 · 15분 경기 · 라운드 휴식 없음 → 네 라운드.
AnchigiSchedule _day() => AnchigiSchedule(rest: 0);

SolveRequest _req(
  List<AnchigiPlayer> present, {
  String mode = 'free',
  List<String> gameKinds = const [],
}) => SolveRequest(
  present: present,
  stat: {},
  round: 1,
  nGames: 3,
  mode: mode,
  prio: 'custom',
  allowed: const ['mb1li'],
  schedule: _day(),
  gameKinds: gameKinds,
);

List<SlotAssign> _onCourt(GameResult g) => [
  for (final t in g.teams)
    for (final a in t)
      if (!a.empty) a,
];

void main() {
  test('아직 안 온 사람은 도착한 뒤 시작하는 경기부터 들어간다', () {
    final first = AnchigiSolver(_req(pickup())).solveRound()!;
    for (final g in first.games) {
      expect(_onCourt(g).any((a) => a.id == 'p10'), isFalse);
      expect(g.bench.any((b) => b.id == 'p10'), isFalse);
      expect(g.left.map((x) => (x.id, x.late)), [('p10', true)]);
    }
    // 2R 은 14:45 · 15:00 · 15:15 에 시작한다.
    final second = AnchigiSolver(
      _req(pickup()).copyWith(round: 2),
    ).solveRound()!;
    expect(second.games.map((g) => g.left.length), [1, 0, 0]);
  });

  test('26일 명단 21명: 연속 휴식 없음 · 같은 팀 최대 4번 · 출전 7경기(한 명만 6)', () {
    final present = pickup();
    final req = _req(present);
    final rounds = planDayIsolate(req)!;
    expect(req.stat, isEmpty, reason: '뽑기만으로 기록이 바뀌지 않는다');
    expect(rounds.map((r) => r.round), [1, 2, 3, 4]);
    final run = <String, int>{}, play = <String, int>{}, pair = <String, int>{};
    for (final g in rounds.expand((r) => r.games)) {
      final on = _onCourt(g);
      final ids = [
        for (final a in on) a.id,
        for (final x in [...g.bench, ...g.left]) x.id,
      ];
      expect(ids.length, 21);
      expect(ids.toSet().length, 21);
      for (final a in on) {
        play[a.id] = (play[a.id] ?? 0) + 1;
        run[a.id] = 0;
        expect(
          present.firstWhere((p) => p.id == a.id).pos,
          contains(a.pos),
          reason: '고른 자리에만 선다',
        );
      }
      for (final b in g.bench) {
        run[b.id] = (run[b.id] ?? 0) + 1;
        expect(run[b.id], lessThan(2), reason: '두 경기 연속 쉬지 않는다');
      }
      for (final t in g.teams) {
        for (final a in t) {
          for (final b in t) {
            if (a.id.compareTo(b.id) < 0) {
              pair['${a.id}|${b.id}'] = (pair['${a.id}|${b.id}'] ?? 0) + 1;
            }
          }
        }
      }
    }
    expect(pair.values.every((n) => n <= 4), isTrue);
    for (final p in present) {
      expect(
        play[p.id],
        p.id == 'p10' ? 5 : inInclusiveRange(6, 7),
        reason: p.name,
      );
    }
    // 144자리 = 19명 × 7 + 6 + 늦게 온 사람 5.
    expect(play.values.where((n) => n == 7).length, 19);
  });

  test('고정한 자리와 팀을 하루 내내 지킨다', () {
    final present = pickup();
    present[8]
      ..pin = {'v6': 'OH'}
      ..pinTeam = 1;
    var seen = 0;
    for (final r in planDayIsolate(_req(present))!) {
      expect(r.pinsRelaxed, isFalse);
      for (final g in r.games) {
        expect(g.teams[0].any((a) => a.id == 'p8'), isFalse);
        for (final a in g.teams[1].where((a) => a.id == 'p8')) {
          seen++;
          expect(a.pos, 'OH');
        }
      }
    }
    expect(seen, greaterThanOrEqualTo(5));
  });

  test('A · B · C 고정은 코어를 섞지 않는다', () {
    const seats = ['S', 'OP', 'OH', 'OH', 'MB', 'Li'];
    final present = [
      for (var i = 0; i < 18; i++)
        AnchigiPlayer(id: 'p$i', name: 'P$i', tier: {seats[i % 6]: 'main'}),
    ];
    for (final r in planDayIsolate(_req(present, mode: 'abc'))!) {
      expect(r.mode, 'abc');
      for (final g in r.games) {
        for (var t = 0; t < 2; t++) {
          final core =
              g.cores!['ABC'.indexOf(
                g.names[t].substring(g.names[t].length - 1),
              )];
          expect(
            g.teams[t].map((a) => a.id).toSet(),
            core.map((p) => p.id).toSet(),
          );
        }
      }
    }
  });

  test('여자겜의 성별 조건을 하루치에서도 지킨다', () {
    final present = pickup();
    for (var i = 0; i < present.length; i++) {
      present[i]
        ..gender = i % 3 == 0 ? 'f' : 'm'
        ..come = null;
    }
    final women = {
      for (final p in present)
        if (p.gender == 'f') p.id,
    };
    for (final r in planDayIsolate(
      _req(present, gameKinds: const ['', 'f', '']),
    )!) {
      final g = r.games[1];
      expect(g.kind, 'f');
      if (g.relaxed.isNotEmpty) continue;
      final n = [
        for (final t in g.teams) t.where((a) => women.contains(a.id)).length,
      ];
      expect(n[0] + n[1], women.length, reason: '여자가 모두 뛴다');
      expect((n[0] - n[1]).abs(), lessThanOrEqualTo(1));
    }
  });

  group('저장소', () {
    late AnchigiStore s;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      s = AnchigiStore();
      await s.load();
      s.players = pickup();
      s.mode = 'free';
      s.allowed = ['mb1li'];
      s.schedule = _day();
    });

    test('확정하면 이어지고, 중간에 다시 뽑으면 남은 라운드만 나온다', () async {
      await s.drawDay();
      expect(s.plannedRounds.length, 4);
      expect(s.dayBalance!.restTwice, 0);
      expect(AnchigiImageData.of(s).rounds.length, 4, reason: '그림에 하루가 다 담긴다');

      // 앱을 껐다 켜도 뒤 라운드까지 남는다.
      final back = AnchigiStore();
      await back.load();
      expect(back.plannedRounds.length, 4);
      expect(back.players[10].come, '15:00');
      expect(back.current!.games.first.left.single.late, isTrue);

      final second = s.current!.next!.first.games;
      s.commit();
      expect(s.round, 2);
      expect(s.current!.games, same(second));
      expect(s.current!.next!.length, 2);
      expect(AnchigiImageData.of(s).rounds.length, 4);

      s.renamePlayer('p0', '새이름');
      expect(
        s.current!.next!
            .expand((r) => r.games)
            .expand(_onCourt)
            .where((a) => a.id == 'p0')
            .every((a) => a.name == '새이름'),
        isTrue,
      );

      s.setHere('p3', false);
      expect(s.current, isNull, reason: '명단이 바뀌면 하루치를 버린다');
      await s.drawDay();
      expect(s.plannedRounds.map((r) => r.round), [2, 3, 4]);
      expect(
        s.plannedRounds
            .expand((r) => r.games)
            .expand(_onCourt)
            .any((a) => a.id == 'p3'),
        isFalse,
      );
    });

    test('뽑는 사이 명단을 바꾸면 옛 결과를 쓰지 않는다', () async {
      final run = s.draw();
      s.setHere('p3', false);
      await run;
      expect(s.current, isNull);
      expect(s.drawing, isFalse);
    });

    test('새 날짜로 명단을 옮길 때 도착 시각은 비운다', () {
      s.addDay('2026-12-27', '', copyRoster: true);
      expect(s.players.every((p) => p.come == null), isTrue);
    });
  });
}
