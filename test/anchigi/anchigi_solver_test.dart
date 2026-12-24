// 솔버 정확성 검증 — 배치가 규칙(가능 포지션, 코어 제약, 예산)을 지키는지.
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/anchigi/anchigi_constants.dart';
import 'package:nulloongzido/models/anchigi/anchigi_player.dart';
import 'package:nulloongzido/models/anchigi/anchigi_round.dart';
import 'package:nulloongzido/models/anchigi/anchigi_schedule.dart';
import 'package:nulloongzido/services/anchigi/anchigi_solver.dart';

/// 모든 포지션을 주로 보는 만능 선수(제약 검증용 기본 재료).
AnchigiPlayer p(String name, Map<String, String> tier, {String? leave}) =>
    AnchigiPlayer(
      id: 'id_$name',
      name: name,
      tier: tier,
      here: true,
      leave: leave,
    );

Map<String, String> allMain() => {for (final q in kPos) q: 'main'};

List<AnchigiPlayer> roster(int n) =>
    List.generate(n, (i) => p('P$i', allMain()));

SolveRequest req(
  List<AnchigiPlayer> present, {
  String mode = 'abc',
  String prio = 'custom',
  String sport = 'v6',
  String tactic = '5-1',
  int? flexSlots,
  bool tryAll = false,
  int nGames = 3,
  List<String>? allowed,
  Map<String, AnchigiStat>? stat,
  AnchigiSchedule? schedule,
  int round = 1,
  Map<String, int> benchStreak = const {},
  List<String> gameKinds = const [],
  List<int> teamSizes = const [9, 9],
  Map<String, int> missed = const {},
}) => SolveRequest(
  gameKinds: gameKinds,
  teamSizes: teamSizes,
  missed: missed,
  benchStreak: benchStreak,
  present: present,
  stat: stat ?? {},
  round: round,
  nGames: nGames,
  mode: mode,
  prio: prio,
  sport: sport,
  tactic: tactic,
  flexSlots: flexSlots,
  tryAll: tryAll,
  allowed: allowed ?? ['mb2', 'mb1li', 'mb2li'],
  schedule: schedule ?? AnchigiSchedule(),
);

/// 배치된 모든 사람이 자기가 가능한 포지션에 있는지.
void expectPositionsValid(RoundResult r, List<AnchigiPlayer> pool) {
  final byId = {for (final q in pool) q.id: q};
  for (final g in r.games) {
    for (final team in g.teams) {
      for (final a in team) {
        if (a.empty) continue;
        expect(
          byId[a.id]!.pos.contains(a.pos),
          isTrue,
          reason: '${a.name}은(는) ${a.pos}를 볼 수 없음',
        );
      }
    }
  }
}

/// 한 경기에 같은 사람이 두 번 나오지 않는지.
void expectNoDuplicates(RoundResult r) {
  for (final g in r.games) {
    final ids = <String>[];
    for (final team in g.teams) {
      ids.addAll(team.map((a) => a.id));
    }
    expect(ids.toSet().length, ids.length, reason: '한 경기에 중복 출전');
  }
}

/// 배치된 팀이 허용 템플릿 중 하나와 정확히 일치하는지.
void expectTeamsMatchTemplate(RoundResult r, List<String> allowed) {
  final want = kTemplates
      .where((t) => allowed.contains(t.id))
      .map((t) => (t.slots.map((sl) => sl.role).toList()..sort()).join(','))
      .toSet();
  for (final g in r.games) {
    for (final team in g.teams) {
      final got = (team.map((a) => a.pos).toList()..sort()).join(',');
      expect(want, contains(got), reason: '팀 구성이 템플릿과 불일치: $got');
    }
  }
}

void main() {
  group('기본 배치 유효성', () {
    test('ABC 모드 12명 — 포지션·중복·템플릿 규칙을 모두 지킨다', () {
      final pool = roster(12);
      final r = AnchigiSolver(req(pool)).solveRound();
      expect(r, isNotNull);
      expect(r!.games.length, 3);
      expectPositionsValid(r, pool);
      expectNoDuplicates(r);
      expectTeamsMatchTemplate(r, ['mb2', 'mb1li', 'mb2li']);
    });

    test('자유 모드 14명 — 규칙을 지키고 팀 이름은 항상 A/B', () {
      final pool = roster(14);
      final r = AnchigiSolver(req(pool, mode: 'free')).solveRound();
      expect(r, isNotNull);
      expectPositionsValid(r!, pool);
      expectNoDuplicates(r);
      for (final g in r.games) {
        expect(g.names, ['A', 'B']);
        expect(g.cores, isNull);
      }
    });

    test('mb2만 허용하면 모든 팀이 리베로 없는 6인 구성', () {
      final pool = roster(12);
      final r = AnchigiSolver(req(pool, allowed: ['mb2'])).solveRound();
      expect(r, isNotNull);
      expectTeamsMatchTemplate(r!, ['mb2']);
      for (final g in r.games) {
        for (final team in g.teams) {
          expect(team.length, 6);
          expect(team.where((a) => a.pos == 'Li'), isEmpty);
        }
      }
    });
  });

  group('ABC 코어 제약', () {
    test('코어 선수는 자기 팀 경기에 반드시 출전한다', () {
      final pool = roster(15);
      final r = AnchigiSolver(req(pool)).solveRound();
      expect(r, isNotNull);

      for (var gi = 0; gi < r!.games.length; gi++) {
        final g = r.games[gi];
        final cores = g.cores;
        expect(cores, isNotNull, reason: 'ABC 모드는 코어 정보를 담아야 함');

        final pair = kPairs[gi % 3];
        final onCourt = <String>{
          for (final team in g.teams) ...team.map((a) => a.id),
        };
        final leftIds = g.left.map((l) => l.id).toSet();

        // 팀1 코어(X), 팀2 코어(Y)는 퇴장자가 아니면 전원 출전.
        for (final teamIdx in [0, 1]) {
          for (final m in cores![pair[teamIdx]]) {
            if (leftIds.contains(m.id)) continue;
            expect(
              onCourt.contains(m.id),
              isTrue,
              reason: '${gi + 1}경기: 코어 ${m.name}이(가) 코트 밖',
            );
            // 자기 팀에 있어야 한다.
            expect(
              g.teams[teamIdx].any((a) => a.id == m.id),
              isTrue,
              reason: '${gi + 1}경기: 코어 ${m.name}이(가) 상대 팀에 있음',
            );
          }
        }
      }
    });

    test('참석 인원이 2T~3T 밖이면 자유 편성으로 내려간다', () {
      // 6인 템플릿만 허용 → 12~18명. 19명은 범위 밖.
      final solver = AnchigiSolver(req(roster(19), allowed: ['mb2']));
      expect(solver.diagnose().any((d) => d.kind == 'abc'), isTrue);
      final r = solver.solveRound();
      // 못 뽑는다고 막는 대신, 자유 편성으로 짜고 그 사실을 남긴다.
      expect(r, isNotNull);
      expect(r!.abcFellBack, isTrue);
      expect(r.mode, 'free');
    });
  });

  group('인원이 모자랄 때', () {
    test('9명이어도 뽑히고 못 채운 자리는 (필요)로 남는다', () {
      final pool = roster(9);
      final r = AnchigiSolver(req(pool, mode: 'free')).solveRound();
      expect(r, isNotNull);
      expect(r!.hasNeed, isTrue);
      for (final g in r.games) {
        final all = [...g.teams[0], ...g.teams[1]];
        final empties = all.where((x) => x.empty).toList();
        expect(empties, isNotEmpty);
        // 온 사람은 전원 코트에 선다.
        expect(all.length - empties.length, 9);
        // 빈자리 목록과 코트의 빈 칸이 일치해야 한다.
        expect(
          [...g.need[0], ...g.need[1]]..sort(),
          empties.map((x) => x.pos).toList()..sort(),
        );
        // 한쪽 팀만 텅 비지 않게 나눈다.
        expect(
          (g.need[0].length - g.need[1].length).abs(),
          lessThanOrEqualTo(2),
        );
      }
      expectPositionsValid(r, pool);
    });

    test('아무도 못 서는 자리는 비운다 — 리베로 가능자가 없어도 뽑힌다', () {
      final pool = List.generate(
        12,
        (i) => p('P$i', {'S': 'sub', 'OP': 'sub', 'OH': 'sub', 'MB': 'sub'}),
      );
      final r = AnchigiSolver(
        req(pool, mode: 'free', allowed: ['mb1li']),
      ).solveRound();
      expect(r, isNotNull);
      expect(r!.games.first.need.expand((x) => x), contains('Li'));
      expectPositionsValid(r, pool);
    });
  });

  group('검수에서 나온 것들', () {
    test('자리를 볼 사람이 자리 수보다 적어도 뽑히고 (필요)로 남는다', () {
      // 18명 중 세터를 볼 사람은 한 명인데 코트에는 세터 자리가 둘(팀당 하나)
      final pool = [
        p('S0', {'S9': 'main'}),
        for (var i = 1; i < 18; i++)
          p('P$i', {
            'QK': 'main',
            'L9': 'sub',
            'R9': 'sub',
            'CH': 'sub',
            'BK': 'sub',
          }),
      ];
      final solver = AnchigiSolver(
        req(pool, mode: 'free', sport: 'v9', allowed: ['v9q1']),
      );
      expect(solver.shortHanded(), isTrue, reason: '미리 알려줘야 한다');
      final r = solver.solveRound();
      expect(r, isNotNull, reason: '막지 말고 뽑아야 한다');
      for (final g in r!.games) {
        expect([...g.need[0], ...g.need[1]], contains('S9'));
      }
    });

    test('고정 때문에 A · B · C 가 막히면 고정을 풀지, 자유 편성으로 내려가지 않는다', () {
      // 12명 · 6인 팀이면 C 코어가 0명이라 C 로 지정한 사람은 들어갈 자리가 없다.
      final pool = roster(12);
      pool[0].pinTeam = 2;
      final solver = AnchigiSolver(req(pool, allowed: ['mb2']));
      final r = solver.solveRound();
      expect(r, isNotNull, reason: '배치는 나와야 한다');
      expect(solver.pinsRelaxed, isTrue, reason: '고정을 풀었다고 알려야 한다');
      expect(solver.abcFellBack, isFalse, reason: 'A · B · C 를 포기할 일이 아니다');
      expect(r!.games.first.cores, isNotNull);
    });

    test('9인제 세터 전용도 과출전하면 자리를 열어 준다', () {
      // 세터를 볼 수 있는 사람 셋(S0 는 세터 전용이고 많이 뛴 상태) + 대기가 생기는 인원.
      final pool = [
        p('S0', {'S9': 'main'}),
        p('S1', {'S9': 'main', 'QK': 'sub', 'BK': 'sub'}),
        p('S2', {'S9': 'sub', 'CH': 'main', 'BK': 'sub'}),
        for (var i = 3; i < 21; i++)
          p('P$i', {
            'QK': 'main',
            'L9': 'sub',
            'R9': 'sub',
            'CH': 'sub',
            'BK': 'sub',
          }),
      ];
      final r = AnchigiSolver(
        req(
          pool,
          mode: 'free',
          sport: 'v9',
          allowed: ['v9q1'],
          stat: {'id_S0': AnchigiStat(play: 6)},
        ),
      ).solveRound();
      expect(r, isNotNull);
      var played = 0;
      for (final g in r!.games) {
        for (final team in g.teams) {
          if (team.any((x) => x.id == 'id_S0')) played++;
        }
      }
      expect(played, lessThan(3), reason: '많이 뛴 세터 전용은 한 번은 쉬어야 한다');
    });
  });

  group('9인제', () {
    test('18명이면 포메이션 아홉 자리를 채운다', () {
      final pool = List.generate(18, (i) => p('P$i', {}));
      final r = AnchigiSolver(
        req(pool, mode: 'free', sport: 'v9', allowed: ['v9q2']),
      ).solveRound();
      expect(r, isNotNull);
      for (final g in r!.games) {
        for (var ti = 0; ti < g.teams.length; ti++) {
          expect(g.teams[ti].length, 9);
          final tpl = templateById(g.tpls![ti]);
          expect(tpl, isNotNull, reason: '어떤 포메이션으로 짰는지 남아야 한다');
          // 자리 구성이 포메이션 정의와 같아야 한다(속공 수 · 줄 인원).
          expect(
            g.teams[ti].map((x) => x.pos).toList(),
            tpl!.slots.map((sl) => sl.role).toList(),
          );
          expect(tpl.rows!.fold<int>(0, (a, b) => a + b), 9);
        }
      }
      expect(r.hasNeed, isFalse);
    });

    test('포메이션마다 속공 수가 1 · 2 · 3 으로 갈린다', () {
      final counts = templatesOfSport(
        'v9',
      ).map((t) => t.slots.where((sl) => sl.role == 'QK').length).toList();
      expect(counts, [1, 2, 3]);
      expect(templatesOfSport('v9').map((t) => t.rows), [
        [2, 4, 3],
        [3, 4, 2],
        [4, 3, 2],
      ]);
    });

    test('12명이면 여섯 자리를 (필요)로 남긴다', () {
      final pool = List.generate(12, (i) => p('P$i', {}));
      final r = AnchigiSolver(
        req(pool, mode: 'free', sport: 'v9', allowed: ['v9q1']),
      ).solveRound();
      expect(r, isNotNull);
      for (final g in r!.games) {
        final all = [...g.teams[0], ...g.teams[1]];
        expect(all.where((x) => x.empty).length, 6);
      }
    });
  });

  group('6인제 전술', () {
    test('5-1 은 코트에 세터가 한 명', () {
      final r = AnchigiSolver(req(roster(12), mode: 'free')).solveRound();
      expect(r, isNotNull);
      for (final g in r!.games) {
        for (final team in g.teams) {
          expect(team.where((x) => x.pos == 'S').length, 1);
        }
      }
    });

    test('6-2 는 코트에 세터가 두 명 — 하나는 라이트(존 4) 자리', () {
      final r = AnchigiSolver(
        req(roster(12), mode: 'free', tactic: '6-2', allowed: ['mb2x62']),
      ).solveRound();
      expect(r, isNotNull, reason: '6-2 로도 배치가 나와야 한다');
      for (final g in r!.games) {
        for (final team in g.teams) {
          final setters = team.where((x) => x.pos == 'S').toList();
          expect(setters.length, 2);
          expect(setters.map((x) => x.zone).toList()..sort(), [1, 4]);
        }
      }
    });

    test('한 존에 두 명이 서지 않는다', () {
      final r = AnchigiSolver(req(roster(12), mode: 'free')).solveRound();
      for (final g in r!.games) {
        for (final team in g.teams) {
          final zones = team.where((x) => !x.off).map((x) => x.zone).toList();
          expect(zones.toSet().length, zones.length);
        }
      }
    });
  });

  group('고정(핀)', () {
    test('자리를 고정하면 그 자리에만 선다', () {
      final pool = roster(12);
      pool[0].tier
        ..clear()
        ..addAll({'S': 'main', 'OH': 'sub'});
      pool[0].pin['v6'] = 'S';
      final r = AnchigiSolver(req(pool, mode: 'free')).solveRound();
      expect(r, isNotNull);
      var seen = 0;
      for (final g in r!.games) {
        for (final team in g.teams) {
          for (final a in team) {
            if (a.id == pool[0].id) {
              seen++;
              expect(a.pos, 'S');
            }
          }
        }
      }
      expect(seen, greaterThan(0), reason: '고정한 사람은 실제로 뛰어야 한다');
    });

    test('팀을 고정하면 그 코어로 간다', () {
      final pool = roster(14);
      pool[0].pinTeam = 2; // C 코어
      final r = AnchigiSolver(req(pool)).solveRound();
      expect(r, isNotNull);
      expect(r!.games.first.cores![2].any((x) => x.id == pool[0].id), isTrue);
    });

    test('고정을 다 지킬 수 없으면 풀고 뽑되 그 사실을 남긴다', () {
      // 열두 명 전원을 세터 자리에 고정 → 지킬 수 없다.
      final pool = List.generate(
        12,
        (i) => p('P$i', {'S': 'main', 'OH': 'sub'})..pin['v6'] = 'S',
      );
      final r = AnchigiSolver(req(pool, mode: 'free')).solveRound();
      expect(r, isNotNull, reason: '고정을 풀어서라도 배치는 나와야 한다');
      expect(r!.pinsRelaxed, isTrue);
    });
  });

  group('연속 대기', () {
    test('13명 3경기에서 같은 사람이 두 번 쉬지 않는다', () {
      final pool = roster(13);
      final r = AnchigiSolver(req(pool, mode: 'free')).solveRound();
      expect(r, isNotNull);
      final benched = [for (final g in r!.games) ...g.bench.map((b) => b.id)];
      // 13명·3경기면 구성에 따라 대기가 없는 경기도 있다(6+7=13).
      // 중요한 건 같은 사람이 연달아 쉬지 않는 것.
      expect(
        benched.toSet().length,
        benched.length,
        reason: '한 사람이 한 라운드에 두 번 쉬면 안 된다',
      );
    });
  });

  group('경계 조건', () {
    test('참석 = 2T (C코어 0명) — 배치는 되고 C코어는 비어 있다', () {
      final pool = roster(12);
      final r = AnchigiSolver(req(pool, allowed: ['mb2'])).solveRound();
      expect(r, isNotNull);
      expect(r!.games.first.cores![2], isEmpty);
      // 전원 출전이므로 대기 없음.
      for (final g in r.games) {
        expect(g.bench, isEmpty);
      }
      expectPositionsValid(r, pool);
    });

    test('참석 = 3T (대기 0명) — 모든 경기가 12명을 채운다', () {
      final pool = roster(18);
      final r = AnchigiSolver(req(pool, allowed: ['mb2'])).solveRound();
      expect(r, isNotNull);
      for (final g in r!.games) {
        expect(g.teams[0].length + g.teams[1].length, 12);
        expect(g.bench.length, 6); // 18명 중 12명 출전
      }
      expectPositionsValid(r, pool);
    });

    test('인원이 최소 코트 인원보다 적으면 진단이 short를 낸다', () {
      final solver = AnchigiSolver(req(roster(9)));
      final d = solver.diagnose();
      expect(d.first.kind, 'short');
      expect(d.first.params['n'], '9');
      expect(solver.shortHanded(), isTrue);
      // 진단이 나와도 뽑기 자체를 막지는 않는다(빈 자리로 보여준다).
      expect(solver.solveRound(), isNotNull);
    });
  });

  group('퇴장 처리', () {
    test('경기 종료 시각 전에 가는 사람은 그 경기에서 빠진다', () {
      // 게임 시작 14:00, 경기당 15분 → 1경기 14:00~14:15, 2경기 ~14:30, 3경기 ~14:45.
      final pool = roster(13);
      pool[0] = p('일찍가', allMain(), leave: '14:20');
      final r = AnchigiSolver(req(pool)).solveRound();
      expect(r, isNotNull);

      // 1·2경기는 14:15/14:30 종료 → 14:20이면 2경기부터 제외.
      expect(r!.games[0].left.map((l) => l.name), isNot(contains('일찍가')));
      expect(r.games[1].left.map((l) => l.name), contains('일찍가'));
      expect(r.games[2].left.map((l) => l.name), contains('일찍가'));

      // 빠진 경기에는 코트에도 대기에도 없어야 한다.
      for (final gi in [1, 2]) {
        final g = r.games[gi];
        final ids = <String>{
          for (final team in g.teams) ...team.map((a) => a.id),
          ...g.bench.map((b) => b.id),
        };
        expect(ids.contains('id_일찍가'), isFalse);
      }
    });
  });

  group('예산(비주 포지션) 제약', () {
    test('실험 자리 0이면 주 자리만으로 채워진다', () {
      // 모두가 전 자리 main이므로 실험 자리 0으로 충분.
      final r = AnchigiSolver(req(roster(12), flexSlots: 0)).solveRound();
      expect(r, isNotNull);
      expect(r!.budget, 0);
      for (final g in r.games) {
        expect(g.nonMain, [0, 0]);
      }
    });

    test('주 포지션이 모자라면 comp에서도 예산이 완화된다', () {
      // 세터 주전 2명 + 나머지는 세터를 sub로만 볼 수 있는 12명 구성.
      // 팀은 2개이므로 세터 main이 2명이면 충분하지만, MB main을 없애서
      // 어느 팀이든 비주를 써야만 하도록 만든다.
      final pool = <AnchigiPlayer>[];
      for (var i = 0; i < 12; i++) {
        pool.add(
          p('Q$i', {
            'S': 'main',
            'OP': 'main',
            'OH': 'main',
            'MB': 'sub', // 센터는 아무도 주전이 아님 → 반드시 비주 사용
            'Li': 'main',
          }),
        );
      }
      final solver = AnchigiSolver(req(pool, flexSlots: 0, allowed: ['mb2']));
      final r = solver.solveRound();
      expect(r, isNotNull);
      // mb2는 팀당 MB가 2자리 → 팀당 비주 2명 필요 → 예산이 2까지 올라간다.
      expect(r!.budget, greaterThanOrEqualTo(2));
      expect(r.budget, greaterThan(0));
    });
  });

  group('진단', () {
    test('리베로만 가능한 사람이 자리보다 많으면 only', () {
      final pool = <AnchigiPlayer>[];
      for (var i = 0; i < 9; i++) {
        pool.add(p('L$i', {'Li': 'main'})); // 리베로 전용 9명
      }
      for (var i = 0; i < 5; i++) {
        pool.add(p('A$i', allMain()));
      }
      // mb1li: 팀당 Li 1자리 → 최대 2자리. 대기를 감안해도 9명은 과다.
      final d = AnchigiSolver(req(pool, allowed: ['mb1li'])).diagnose();
      expect(d.any((x) => x.kind == 'only' && x.params['pos'] == 'Li'), isTrue);
    });

    test('세터 가능자가 자리보다 적으면 few', () {
      final pool = <AnchigiPlayer>[];
      // 세터 가능 1명뿐 — 팀이 2개라 2자리가 필요.
      pool.add(p('S0', {'S': 'main', 'OH': 'main'}));
      for (var i = 0; i < 13; i++) {
        pool.add(p('N$i', {'OP': 'main', 'OH': 'main', 'MB': 'main'}));
      }
      final d = AnchigiSolver(req(pool, allowed: ['mb2'])).diagnose();
      expect(d.any((x) => x.kind == 'few' && x.params['pos'] == 'S'), isTrue);
    });

    test('충분한 명단이면 진단이 비어 있다', () {
      expect(AnchigiSolver(req(roster(14))).diagnose(), isEmpty);
    });
  });

  group('출전 기록 반영', () {
    test('자유 모드에서 많이 뛴 사람이 대기로 밀린다', () {
      // mb2만 허용 → 항상 6+6=12명 출전, 13명 중 1명 대기.
      // 자유 모드라 코어 제약이 없어 공정성 점수만으로 결정된다.
      final pool = roster(13);
      final stat = <String, AnchigiStat>{
        for (final q in pool) q.id: AnchigiStat(),
      };
      stat['id_P0'] = AnchigiStat(play: 20, bench: 0);

      for (var trial = 0; trial < 5; trial++) {
        final r = AnchigiSolver(
          req(pool, mode: 'free', stat: stat, nGames: 1, allowed: ['mb2']),
        ).solveRound();
        expect(r, isNotNull);
        expect(r!.games[0].bench.length, 1);
        expect(
          r.games[0].bench.first.id,
          'id_P0',
          reason: '20회 더 뛴 사람이 대기해야 함',
        );
      }
    });

    test('ABC 코어에 묶이면 많이 뛰었어도 출전한다', () {
      // 코어 제약은 공정성 점수보다 우선한다(원본 설계). A/B 코어면 반드시 출전.
      final pool = roster(13);
      final stat = <String, AnchigiStat>{
        for (final q in pool) q.id: AnchigiStat(),
      };
      stat['id_P0'] = AnchigiStat(play: 20, bench: 0);

      final r = AnchigiSolver(
        req(pool, stat: stat, nGames: 1, allowed: ['mb2']),
      ).solveRound();
      expect(r, isNotNull);
      final g = r!.games[0];
      final coreOfP0 = [
        0,
        1,
        2,
      ].firstWhere((c) => g.cores![c].any((m) => m.id == 'id_P0'));
      final onCourt = <String>{
        for (final team in g.teams) ...team.map((a) => a.id),
      };
      // 1경기는 A(0) vs B(1). C(2) 코어만 대기 가능.
      if (coreOfP0 != 2) {
        expect(onCourt.contains('id_P0'), isTrue);
      }
    });

    test('10라운드를 돌리면 출전 편차가 벌어지지 않는다', () {
      // 공정성 수렴 검증: 자유 모드 13명으로 10라운드 누적.
      final pool = roster(13);
      final stat = <String, AnchigiStat>{
        for (final q in pool) q.id: AnchigiStat(),
      };

      for (var rnd = 1; rnd <= 10; rnd++) {
        final r = AnchigiSolver(
          req(
            pool,
            mode: 'free',
            stat: stat,
            round: rnd,
            nGames: 3,
            allowed: ['mb2'],
          ),
        ).solveRound();
        expect(r, isNotNull, reason: '$rnd라운드 배치 실패');
        // 확정(commit)과 같은 방식으로 누적.
        for (final g in r!.games) {
          for (final team in g.teams) {
            for (final a in team) {
              final s = stat[a.id]!;
              s.play++;
              s.pos[a.pos] = (s.pos[a.pos] ?? 0) + 1;
            }
          }
          for (final b in g.bench) {
            stat[b.id]!.bench++;
          }
        }
      }

      final plays = pool.map((q) => stat[q.id]!.play).toList();
      final benches = pool.map((q) => stat[q.id]!.bench).toList();
      final spread =
          plays.reduce((a, b) => a > b ? a : b) -
          plays.reduce((a, b) => a < b ? a : b);
      final benchSpread =
          benches.reduce((a, b) => a > b ? a : b) -
          benches.reduce((a, b) => a < b ? a : b);

      // 30경기 × 12자리 = 360자리를 13명이 나눠 가짐(1인 평균 27.7).
      expect(plays.reduce((a, b) => a + b), 30 * 12);
      expect(spread, lessThanOrEqualTo(3), reason: '출전 편차: $plays');
      expect(benchSpread, lessThanOrEqualTo(3), reason: '대기 편차: $benches');
    });

    test('포지션 분배도 한쪽으로 몰리지 않는다', () {
      // 전 포지션 가능자만 있으면 varietyW가 같은 포지션 반복을 막아야 한다.
      final pool = roster(12);
      final stat = <String, AnchigiStat>{
        for (final q in pool) q.id: AnchigiStat(),
      };

      for (var rnd = 1; rnd <= 6; rnd++) {
        final r = AnchigiSolver(
          req(
            pool,
            mode: 'free',
            stat: stat,
            round: rnd,
            nGames: 3,
            allowed: ['mb2'],
          ),
        ).solveRound();
        expect(r, isNotNull);
        for (final g in r!.games) {
          for (final team in g.teams) {
            for (final a in team) {
              final s = stat[a.id]!;
              s.play++;
              s.pos[a.pos] = (s.pos[a.pos] ?? 0) + 1;
            }
          }
        }
      }

      // 18경기 동안 아무도 한 포지션만 계속 서지 않아야 한다.
      for (final q in pool) {
        final used = stat[q.id]!.pos.entries.where((e) => e.value > 0).length;
        expect(used, greaterThanOrEqualTo(2), reason: '${q.name}이(가) 한 포지션만 섬');
      }
    });
  });

  group('☕ 라운드 첫 경기 쉬기', () {
    bool benchedFirst(RoundResult r, String id) =>
        r.games.first.bench.any((b) => b.id == id);

    for (final mode in ['free', 'abc']) {
      test('대기 자리가 있으면 첫 경기는 쉰다 — $mode', () {
        // 15명: 6인 팀이면 경기마다 3명 대기. 그중 셋이 첫 경기 쉬기.
        for (var k = 0; k < 15; k++) {
          final pool = roster(15);
          for (final q in pool.take(3)) {
            q.restFirst = true;
          }
          final r = AnchigiSolver(
            req(pool, mode: mode, allowed: ['mb2']),
          ).solveRound()!;
          for (final q in pool.take(3)) {
            expect(benchedFirst(r, q.id), isTrue, reason: '${q.name} 첫 경기');
          }
        }
      });
    }

    test('그 사람 없이는 자리가 비면 들어간다', () {
      // 12명 = 코트 12자리, 대기 0. 쉬고 싶어도 빈자리보단 뛴다.
      final pool = roster(12);
      pool.first.restFirst = true;
      final r = AnchigiSolver(
        req(pool, mode: 'free', allowed: ['mb2']),
      ).solveRound()!;
      expect(r.games.first.need.expand((x) => x), isEmpty);
      expect(benchedFirst(r, pool.first.id), isFalse);
    });

    test('두 번째 경기부터는 평소대로', () {
      final pool = roster(13);
      pool.first.restFirst = true;
      final r = AnchigiSolver(
        req(pool, mode: 'free', allowed: ['mb2']),
      ).solveRound()!;
      expect(benchedFirst(r, pool.first.id), isTrue);
      // 첫 경기에 쉬었으니 다음 경기엔 뛴다(연속 대기 벌점).
      expect(r.games[1].bench.any((b) => b.id == pool.first.id), isFalse);
    });
  });

  group('☕ 와 A · B · C', () {
    test('C 로 빼면 코어가 막히는 사람은 C 로 보내지 않는다 — 실험 자리를 더 열지 않는다', () {
      // OP 는 P3 · P9 둘뿐(OP 전용). 둘 다 ☕ 라고 C(2명)로 몰아넣으면
      // A · B 에 OP 가 없어 주 자리가 아닌 자리(실험 자리)를 더 열어야 한다.
      // 웹 #128 처럼 코어 분할 시도의 뒤 절반은 ☕ 를 C 로 보내지 않아 그걸 피한다.
      const cycle = [
        {'S': 'main', 'OH': 'sub'},
        {'OH': 'main', 'MB': 'sub'},
        {'MB': 'main', 'OH': 'sub'},
        {'OP': 'main'},
        {'OH': 'main', 'Li': 'sub'},
        {'Li': 'main', 'OH': 'sub'},
      ];
      for (var k = 0; k < 10; k++) {
        final pool = List.generate(
          14,
          (i) => p('P$i', Map<String, String>.of(cycle[i % cycle.length])),
        );
        pool[3].restFirst = true;
        pool[9].restFirst = true;
        final solver = AnchigiSolver(req(pool));
        final r = solver.solveRound();
        expect(r, isNotNull);
        expect(solver.abcFellBack, isFalse, reason: '자유 편성으로 내려가면 안 된다');
        expect(r!.mode, 'abc');
        expect(r.budget, r.flexAsked, reason: '☕ 때문에 실험 자리를 더 열면 안 된다');
        expect(r.games.expand((g) => g.need).expand((x) => x), isEmpty);
        expectPositionsValid(r, pool);
      }
    });
  });

  group('같이 뛴 사람 섞기', () {
    /// 한 라운드에서 같은 팀이 된 짝 중 '단골 짝'이 몇 번 나왔나.
    int regularPairs(RoundResult r, Set<String> regulars) {
      var n = 0;
      for (final g in r.games) {
        for (final team in g.teams) {
          final ids = team.where((a) => !a.empty).map((a) => a.id).toList();
          for (var i = 0; i < ids.length; i++) {
            for (var j = i + 1; j < ids.length; j++) {
              if (regulars.contains(ids[i]) && regulars.contains(ids[j])) n++;
            }
          }
        }
      }
      return n;
    }

    for (final mode in ['free', 'abc']) {
      test('늘 같이 뛴 여섯은 덜 묶인다 — $mode', () {
        // P0~P5 가 지난 라운드들에서 늘 한 팀이었다고 치고, 18명으로 뽑는다.
        final pool = roster(18);
        final reg = pool.take(6).map((q) => q.id).toSet();
        Map<String, AnchigiStat> history(bool withMates) => {
          for (final q in pool)
            q.id: AnchigiStat(
              play: 6,
              mates: withMates && reg.contains(q.id)
                  ? {
                      for (final o in reg)
                        if (o != q.id) o: 9,
                    }
                  : {},
            ),
        };
        var plain = 0, mixed = 0;
        for (var k = 0; k < 12; k++) {
          plain += regularPairs(
            AnchigiSolver(
              req(
                pool,
                mode: mode,
                prio: 'variety',
                allowed: ['mb2'],
                stat: history(false),
              ),
            ).solveRound()!,
            reg,
          );
          mixed += regularPairs(
            AnchigiSolver(
              req(
                pool,
                mode: mode,
                prio: 'variety',
                allowed: ['mb2'],
                stat: history(true),
              ),
            ).solveRound()!,
            reg,
          );
        }
        if (mode == 'free') {
          expect(
            mixed,
            lessThan(plain * 0.6),
            reason: 'plain=$plain mixed=$mixed',
          );
        } else {
          // A · B · C 18명(6 · 6 · 6)에선 단골 여섯을 코어마다 둘씩 나눠도 경기마다
          // 한 팀에 한 짝은 생긴다 → 라운드당 6이 최소. 그 근처까지 내려와야 한다.
          expect(
            mixed,
            lessThanOrEqualTo(12 * 6 * 1.15),
            reason: 'mixed=$mixed',
          );
          // 최소(72)는 섞어도 못 줄이므로 그 위로 남는 짝끼리 견준다. 총합끼리 견주면
          // plain 이 우연히 90 이하일 때 mixed 가 최소여도 떨어진다.
          const floor = 12 * 6;
          expect(
            mixed - floor,
            lessThan((plain - floor) * 0.6),
            reason: 'plain=$plain mixed=$mixed',
          );
        }
      });
    }
  });

  group('신청 포지션 다 해보기', () {
    // 21명 · 7인 팀(MB 2 + 리베로). 세터만 · OP만 · 리베로만 하는 사람이 셋씩이라
    // A · B · C 의 7인 코어마다 한 명씩 들어가 그 자리를 늘 차지한다. (웹 테스트와 같은 명단)
    const tryout = <Map<String, String>>[
      {'OH': 'main', 'MB': 'sub'},
      {'OH': 'main', 'MB': 'sub'},
      {'MB': 'main', 'S': 'sub', 'OH': 'sub', 'Li': 'sub', 'OP': 'sub'},
      {'OH': 'main', 'MB': 'sub'},
      {'OH': 'main', 'MB': 'sub'},
      {'Li': 'main'},
      {'Li': 'main'},
      {'OH': 'main', 'MB': 'sub'},
      {'OP': 'main'},
      {'MB': 'main'},
      {'S': 'main', 'OH': 'sub'},
      {'OP': 'main', 'OH': 'sub'},
      {'S': 'main'},
      {'S': 'main'},
      {'S': 'main'},
      {'OP': 'main'},
      {'OP': 'sub', 'S': 'main', 'OH': 'sub', 'Li': 'sub'},
      {'OH': 'main', 'MB': 'sub'},
      {'MB': 'main'},
      {'OP': 'main'},
      {'Li': 'main'},
    ];
    List<AnchigiPlayer> pool() => [
      for (var i = 0; i < tryout.length; i++)
        p('P${i + 1}', Map<String, String>.from(tryout[i])),
    ];

    /// 라운드를 n번 뽑아 확정하듯 기록을 쌓는다.
    List<RoundResult> play(
      List<AnchigiPlayer> ps,
      Map<String, AnchigiStat> stat,
      int n, {
      required String mode,
      required bool tryAll,
    }) {
      final out = <RoundResult>[];
      for (var r = 1; r <= n; r++) {
        final res = AnchigiSolver(
          req(
            ps,
            mode: mode,
            stat: {for (final e in stat.entries) e.key: e.value.copy()},
            round: r,
            flexSlots: 2,
            tryAll: tryAll,
            allowed: ['mb2li'],
          ),
        ).solveRound();
        expect(res, isNotNull, reason: '${r}R 배치가 나와야 함');
        out.add(res!);
        for (final g in res.games) {
          for (final team in g.teams) {
            for (final a in team) {
              if (a.empty) continue;
              final s = stat.putIfAbsent(a.id, () => AnchigiStat());
              s.play++;
              s.pos[a.pos] = (s.pos[a.pos] ?? 0) + 1;
            }
          }
          for (final b in g.bench) {
            stat.putIfAbsent(b.id, () => AnchigiStat()).bench++;
          }
        }
      }
      return out;
    }

    List<String> untried(List<AnchigiPlayer> ps, Map<String, AnchigiStat> st) =>
        [
          for (final q in ps)
            for (final pos in q.tier.keys)
              if ((st[q.id]?.pos[pos] ?? 0) == 0) '${q.name}:$pos',
        ];

    test('끄면 A · B · C 에서 세터 자리는 세터 전용만 선다(옵션이 필요한 이유)', () {
      final ps = pool();
      final st = <String, AnchigiStat>{};
      play(ps, st, 3, mode: 'abc', tryAll: false);
      expect(untried(ps, st), contains('P11:S'));
    });

    test('켜면 A · B · C 4라운드 안에 모두 신청한 자리를 한 번씩 선다', () {
      final ps = pool();
      final st = <String, AnchigiStat>{};
      final rs = play(ps, st, 4, mode: 'abc', tryAll: true);
      expect(untried(ps, st), isEmpty);
      for (final r in rs) {
        expectPositionsValid(r, ps);
        expectNoDuplicates(r);
      }
    });

    test('켜도 A · B · C 를 지키고, 쉬는 팀에서 데려온 사람은 안 서 본 자리에만 선다', () {
      final ps = pool();
      final st = <String, AnchigiStat>{};
      for (var r = 1; r <= 3; r++) {
        final before = {for (final e in st.entries) e.key: e.value.copy()};
        final res = play(ps, st, 1, mode: 'abc', tryAll: true).single;
        expect(res.abcFellBack, isFalse);
        final cores = res.games.first.cores!;
        final coreOf = <String, String>{
          for (var c = 0; c < 3; c++)
            for (final x in cores[c]) x.id: kTeamName[c],
        };
        final seen = <String, int>{};
        for (final g in res.games) {
          for (var ti = 0; ti < 2; ti++) {
            for (final a in g.teams[ti]) {
              if (a.empty || coreOf[a.id] == g.names[ti]) continue;
              final prev = before[a.id]?.pos[a.pos] ?? 0;
              expect(
                prev + (seen['${a.id}${a.pos}'] ?? 0),
                0,
                reason: '${a.name}은(는) ${a.pos}를 이미 서 봤음',
              );
              expect(ps.firstWhere((q) => q.id == a.id).tier[a.pos], isNotNull);
            }
          }
          for (final team in g.teams) {
            for (final a in team) {
              if (!a.empty) {
                seen['${a.id}${a.pos}'] = (seen['${a.id}${a.pos}'] ?? 0) + 1;
              }
            }
          }
        }
      }
    });

    test('자유 편성에서도 4라운드 안에 모두 신청한 자리를 선다', () {
      final ps = pool();
      final st = <String, AnchigiStat>{};
      play(ps, st, 4, mode: 'free', tryAll: true);
      expect(untried(ps, st), isEmpty);
    });
  });

  group('두 경기 연속 쉬는 사람 줄이기', () {
    List<AnchigiPlayer> one(String pos, int n) =>
        List.generate(n, (i) => p('$pos$i', {pos: 'main'}));

    test('20명 자유 편성 3라운드 — 라운드가 바뀌는 사이에도 거의 없다', () {
      final ps = [
        ...one('S', 3),
        ...one('OH', 5),
        ...one('OP', 3),
        ...one('MB', 3),
        ...one('Li', 3),
        p('어디든', allMain()),
        p('둘', {'OH': 'main', 'OP': 'sub'}),
        p('셋', {'OH': 'main', 'OP': 'sub', 'MB': 'sub'}),
      ];
      final st = <String, AnchigiStat>{for (final q in ps) q.id: AnchigiStat()};
      final streak = <String, int>{};
      final seq = {for (final q in ps) q.id: ''};
      for (var r = 1; r <= 3; r++) {
        final res = AnchigiSolver(
          req(
            ps,
            mode: 'free',
            allowed: ['mb1li'],
            stat: st,
            round: r,
            benchStreak: Map.of(streak),
          ),
        ).solveRound()!;
        for (final g in res.games) {
          for (final team in g.teams) {
            for (final a in team) {
              final s = st[a.id]!;
              s.play++;
              s.pos[a.pos] = (s.pos[a.pos] ?? 0) + 1;
              for (final o in team) {
                if (o.id != a.id) s.mates[o.id] = (s.mates[o.id] ?? 0) + 1;
              }
              streak[a.id] = 0;
              seq[a.id] = '${seq[a.id]}O';
            }
          }
          for (final b in g.bench) {
            st[b.id]!.bench++;
            streak[b.id] = (streak[b.id] ?? 0) + 1;
            seq[b.id] = '${seq[b.id]}-';
          }
        }
      }
      // 솔버가 난수를 쓴다. 고치기 전에는 한 번에 5~7명이 나왔다.
      final twice = seq.values.where((v) => v.contains('--')).length;
      expect(twice, lessThanOrEqualTo(1), reason: seq.values.join(' '));
    });
  });

  group('경기 종류(남자겜 · 여자겜)와 팀 고정', () {
    // 12/19 픽업 같은 명단: 남 15 · 여 7. [club] 이면 앞의 남자 9명을 A 팀으로 고정한다. 웹 테스트와 같음.
    const v9 = [
      {'S9': 'main', 'BK': 'sub'},
      {'QK': 'main', 'CH': 'sub'},
      {'L9': 'main', 'BK': 'sub'},
      {'CH': 'main', 'R9': 'sub'},
      {'BK': 'main', 'L9': 'sub'},
      {'R9': 'main', 'CH': 'sub'},
      {'BK': 'main', 'CH': 'sub'},
      {'CH': 'main', 'BK': 'sub'},
      {'BK': 'main', 'QK': 'sub'},
    ];
    List<AnchigiPlayer> day({bool club = false}) => [
      for (var i = 0; i < 15; i++)
        p('M$i', Map.of(v9[i % 9]))
          ..gender = 'm'
          ..pinTeam = club && i < 9 ? 0 : null,
      for (var i = 0; i < 7; i++)
        p('W$i', Map.of(v9[(i + 3) % 9]))..gender = 'f',
    ];

    /// 양 팀에서 조건에 맞는 사람 수.
    List<int> count(
      GameResult g,
      List<AnchigiPlayer> ps,
      bool Function(AnchigiPlayer) f,
    ) {
      final byId = {for (final q in ps) q.id: q};
      return [
        for (final team in g.teams)
          team.where((a) => !a.empty && f(byId[a.id]!)).length,
      ];
    }

    List<GameResult> draw(List<AnchigiPlayer> ps, List<String> kinds) =>
        AnchigiSolver(
          req(
            ps,
            mode: 'free',
            sport: 'v9',
            allowed: [for (final t in kTemplates) t.id],
            gameKinds: kinds,
          ),
        ).solveRound()!.games;

    test('남자겜은 남자 전원 출전, 양 팀 남자 수 차이 1 이하', () {
      for (var r = 0; r < 5; r++) {
        final ps = day();
        for (final g in draw(ps, ['m', 'm', 'm'])) {
          final m = count(g, ps, (q) => q.gender == 'm');
          expect(m[0] + m[1], 15);
          expect((m[0] - m[1]).abs(), lessThanOrEqualTo(1));
          expect(g.relaxed, '');
          expect(g.kind, 'm');
        }
      }
    });

    test('여자겜은 여자 전원 출전, 양 팀 여자 수 차이 1 이하', () {
      for (var r = 0; r < 5; r++) {
        final ps = day();
        for (final g in draw(ps, ['f', 'f', 'f'])) {
          final f = count(g, ps, (q) => q.gender == 'f');
          expect(f[0] + f[1], 7);
          expect((f[0] - f[1]).abs(), lessThanOrEqualTo(1));
          expect(g.bench.length, 4);
          expect(g.relaxed, '');
        }
      }
    });

    test('남자겜 + 팀 고정: 고정한 아홉은 A 팀, 남자는 전원 출전', () {
      for (var r = 0; r < 5; r++) {
        final ps = day(club: true);
        for (final g in draw(ps, ['m', '', 'm'])) {
          final pinned = count(g, ps, (q) => q.pinTeam == 0);
          expect(pinned[1], 0, reason: '고정한 사람이 B 로 갔다');
          if (g.kind != 'm') continue;
          expect(pinned[0], 9);
          expect(count(g, ps, (q) => q.gender == 'm')[1], 6);
          expect(g.relaxed, '');
        }
      }
    });

    test('남자가 자리보다 많으면 남자만 서고 여자는 대기에 남는다', () {
      final ps = [
        for (var i = 0; i < 20; i++) p('M$i', {})..gender = 'm',
        for (var i = 0; i < 4; i++) p('W$i', {})..gender = 'f',
      ];
      for (final g in draw(ps, ['m', 'm', 'm'])) {
        expect(count(g, ps, (q) => q.gender == 'f'), [0, 0]);
        expect(count(g, ps, (q) => q.gender == 'm'), [9, 9]);
        expect(g.bench.length, 6);
      }
    });

    test('A · B · C 코어: 남 19 · 여 8 이면 코어마다 남 6~7', () {
      for (var r = 0; r < 5; r++) {
        final ps = [
          for (var i = 0; i < 19; i++) p('M$i', {})..gender = 'm',
          for (var i = 0; i < 8; i++) p('W$i', {})..gender = 'f',
        ];
        final men = {
          for (final q in ps)
            if (q.gender == 'm') q.id,
        };
        final res = AnchigiSolver(
          req(ps, sport: 'v9', allowed: [for (final t in kTemplates) t.id]),
        ).solveRound()!;
        for (final c in res.games.first.cores!) {
          expect(
            c.where((x) => men.contains(x.id)).length,
            inInclusiveRange(6, 7),
          );
        }
      }
    });
  });

  group('자유 편성 팀 고정', () {
    test('A · B 로 고정한 사람은 그 팀에만 서고, C 로 지정한 사람은 자동이다', () {
      final ps = roster(16);
      ps[0].pinTeam = ps[1].pinTeam = 0;
      ps[2].pinTeam = ps[3].pinTeam = 1;
      ps[4].pinTeam = 2;
      for (var r = 0; r < 5; r++) {
        final res = AnchigiSolver(req(ps, mode: 'free')).solveRound()!;
        expect(res.pinsRelaxed, isFalse);
        for (final g in res.games) {
          final a = g.teams[0].map((x) => x.id),
              b = g.teams[1].map((x) => x.id);
          expect(b.any((x) => x == ps[0].id || x == ps[1].id), isFalse);
          expect(a.any((x) => x == ps[2].id || x == ps[3].id), isFalse);
        }
        expect(
          res.games.any(
            (g) => g.teams.any((tm) => tm.any((x) => x.id == ps[4].id)),
          ),
          isTrue,
        );
      }
    });
  });

  group('있었던 경기 중 뛴 비율로 맞추기', () {
    test('한 라운드 늦게 온 사람이 처음부터 있던 사람만큼 뛰지 않는다', () {
      // 20명 · 12자리 · 12경기 — 몫은 약 7경기, 9경기만 있던 사람은 약 5.4경기.
      var sum = 0;
      for (var k = 0; k < 4; k++) {
        final ps = roster(20);
        final late = ps.last.id;
        final st = {for (final q in ps) q.id: AnchigiStat()};
        final streak = <String, int>{};
        for (var r = 1; r <= 4; r++) {
          final res = AnchigiSolver(
            req(
              r == 1 ? ps.take(19).toList() : ps,
              mode: 'free',
              allowed: ['mb1li'],
              stat: st,
              round: r,
              benchStreak: Map.of(streak),
              missed: {if (r > 1) late: 3},
            ),
          ).solveRound()!;
          for (final g in res.games) {
            for (final team in g.teams) {
              for (final a in team) {
                final s = st[a.id]!;
                s.play++;
                s.pos[a.pos] = (s.pos[a.pos] ?? 0) + 1;
                for (final o in team) {
                  if (o.id != a.id) s.mates[o.id] = (s.mates[o.id] ?? 0) + 1;
                }
                streak[a.id] = 0;
              }
            }
            for (final b in g.bench) {
              st[b.id]!.bench++;
              streak[b.id] = (streak[b.id] ?? 0) + 1;
            }
          }
        }
        expect(st[late]!.play + st[late]!.bench, 9);
        sum += st[late]!.play;
        for (final q in ps.take(19)) {
          expect(st[q.id]!.play, inInclusiveRange(6, 9));
        }
      }
      expect(sum / 4, inInclusiveRange(4.5, 6));
    });
  });

  group('9인제 자유 편성 팀 인원', () {
    final roles = posOfSport('v9');
    final all = [for (final t in templatesOfSport('v9')) t.id];
    // 한 자리만 하는 사람들.
    List<AnchigiPlayer> single(int n) => [
      for (var i = 0; i < n; i++) p('P$i', {roles[i % 6]: 'main'}),
    ];

    test('2~9명, 두 팀이 달라도 그 인원대로 짜고 자리는 가능 자리 안이다', () {
      final ps = single(18);
      for (final sz in [
        for (var n = 2; n <= 9; n++) [n, n],
        [7, 8],
        [2, 9],
      ]) {
        final res = AnchigiSolver(
          req(ps, mode: 'free', sport: 'v9', allowed: all, teamSizes: sz),
        ).solveRound()!;
        expectPositionsValid(res, ps);
        for (final g in res.games) {
          expect([for (final t in g.teams) t.length], sz);
          final on = g.teams.expand((t) => t).where((x) => !x.empty).length;
          expect(on + g.bench.length, 18);
          for (final id in g.tpls!) {
            expect(templateById(id), isNotNull, reason: id);
          }
        }
      }
    });

    test('적은 인원이어도 한 자리만 하는 사람이 하루 종일 쉬지 않는다', () {
      final ps = single(12);
      final res = AnchigiSolver(
        req(
          ps,
          mode: 'free',
          sport: 'v9',
          allowed: all,
          teamSizes: [4, 4],
          nGames: 6,
        ),
      ).solveRound()!;
      for (final q in ps) {
        final n = res.games
            .where((g) => g.teams.any((t) => t.any((x) => x.id == q.id)))
            .length;
        expect(n, greaterThanOrEqualTo(2), reason: q.name);
      }
    });

    test('A · B · C 와 6인제에는 팀 인원을 쓰지 않는다', () {
      final abc = AnchigiSolver(
        req(single(24), sport: 'v9', allowed: all, teamSizes: [4, 4]),
      ).solveRound()!;
      expect(abc.games.first.teams.first.length, 9);
      final six = AnchigiSolver(
        req(roster(14), mode: 'free', teamSizes: [3, 3]),
      ).solveRound()!;
      expect(six.games.first.teams.first.length, greaterThanOrEqualTo(6));
    });
  });
}
