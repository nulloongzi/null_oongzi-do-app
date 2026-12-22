// 저장소 검증 — 저장/복원 왕복, 티어 순환 규칙, 확정·초기화 흐름.
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/models/anchigi/anchigi_constants.dart';
import 'package:nulloongzido/models/anchigi/anchigi_round.dart';
import 'package:nulloongzido/services/anchigi/anchigi_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<AnchigiStore> freshStore() async {
  SharedPreferences.setMockInitialValues({});
  final s = AnchigiStore();
  await s.load();
  return s;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('저장·복원', () {
    test('명단·기록·설정이 왕복한다', () async {
      final s = await freshStore();
      s.addPlayer('가나', {'S': 'main', 'OH': 'sub'});
      s.addPlayer('다라', {'MB': 'main'});
      s.setMode('free');
      s.setPrio('variety');
      s.setNGames(4);
      s.setSchedule(warmup: '13:30', perGame: 20, rest: 5);
      s.statOf(s.players.first.id).play = 7;
      await s.persist();

      final back = AnchigiStore();
      await back.load();

      expect(back.players.map((p) => p.name), ['가나', '다라']);
      expect(back.players.first.tier, {'S': 'main', 'OH': 'sub'});
      expect(back.mode, 'free');
      expect(back.prio, 'variety');
      expect(back.nGames, 4);
      expect(back.schedule.warmup, '13:30');
      expect(back.schedule.perGame, 20);
      expect(back.schedule.rest, 5);
      expect(back.stat[back.players.first.id]!.play, 7);
    });

    test('저장된 값이 없으면 기본값', () async {
      final s = await freshStore();
      expect(s.players, isEmpty);
      expect(s.round, 1);
      expect(s.mode, 'abc');
      expect(s.prio, 'custom');
      expect(s.sport, 'v6');
      expect(s.tactic, '5-1');
      expect(s.allowed, [for (final t in kTemplates) t.id]);
      expect(s.nGames, 3);
      expect(s.schedule.warmup, '14:00');
    });

    test('망가진 값은 기본값으로 되돌린다', () async {
      SharedPreferences.setMockInitialValues({
        'anchigi.prio.v1': '"없는값"',
        'anchigi.mode.v1': '"엉뚱"',
        'anchigi.ngames.v1': '99',
        'anchigi.players.v1': '{잘못된 JSON',
      });
      final s = AnchigiStore();
      await s.load();
      expect(s.prio, 'custom');
      expect(s.mode, 'abc');
      expect(s.nGames, 3);
      expect(s.players, isEmpty);
    });
  });

  group('예전 저장본', () {
    test('게임 성격 4단계는 우선순위 + 실험 자리로 옮겨온다', () async {
      SharedPreferences.setMockInitialValues({'anchigi.feel.v1': '"mix"'});
      final s = AnchigiStore();
      await s.load();
      expect(s.prio, 'variety');
      expect(s.flexSlots, 2);
    });

    test('경쟁(comp)은 맞춘 자리 우선 + 실험 자리 0', () async {
      SharedPreferences.setMockInitialValues({'anchigi.feel.v1': '"comp"'});
      final s = AnchigiStore();
      await s.load();
      expect(s.prio, 'custom');
      expect(s.flexSlotsEffective, 0);
    });
  });

  group('자리 티어 순환', () {
    test('자리를 안 고르면 어디든 — 첫 클릭이 주 자리가 된다', () async {
      final s = await freshStore();
      s.addPlayer('테스트', {});
      final id = s.players.first.id;
      // 예전엔 S가 자동으로 박혔다. 지금은 '어디든'으로 들어간다.
      expect(s.players.first.tier, isEmpty);
      expect(s.players.first.isFlex, isTrue);
      expect(s.players.first.pos, kPosBySport['v6']);

      s.cycleTier(id, 'MB');
      expect(s.players.first.tier, {'MB': 'main'});
      expect(s.players.first.isFlex, isFalse);
      // 마지막 자리까지 지우면 다시 '어디든'.
      s.cycleTier(id, 'MB');
      expect(s.players.first.tier, isEmpty);
      expect(s.players.first.isFlex, isTrue);
    });

    test('주가 이미 있으면 다음 포지션은 가능부터', () async {
      final s = await freshStore();
      s.addPlayer('테스트', {'S': 'main'});
      final id = s.players.first.id;

      s.cycleTier(id, 'OH');
      expect(s.players.first.tier['OH'], 'sub');
      s.cycleTier(id, 'OH');
      expect(s.players.first.tier['OH'], 'want');
      s.cycleTier(id, 'OH');
      expect(s.players.first.tier.containsKey('OH'), isFalse);
    });

    test('주를 지우면 남은 포지션이 자동 승격', () async {
      final s = await freshStore();
      s.addPlayer('테스트', {'S': 'main', 'OH': 'sub', 'MB': 'want'});
      final id = s.players.first.id;

      s.cycleTier(id, 'S'); // 주 제거
      final t = s.players.first.tier;
      expect(t.containsKey('S'), isFalse);
      expect(t['OH'], 'main', reason: '남은 첫 포지션이 주로 승격돼야 함');
      expect(s.players.first.mainCount, 1);
    });

    test('☆는 주를 옮기고 기존 주는 가능으로 내린다', () async {
      final s = await freshStore();
      s.addPlayer('테스트', {'S': 'main', 'MB': 'want'});
      final id = s.players.first.id;

      s.promoteTier(id, 'MB');
      expect(s.players.first.tier['MB'], 'main');
      expect(s.players.first.tier['S'], 'sub');
      expect(s.players.first.mainCount, 1);
    });

    test('주는 항상 정확히 하나', () async {
      final s = await freshStore();
      s.addPlayer('테스트', {'S': 'main', 'OP': 'sub', 'OH': 'sub'});
      final id = s.players.first.id;
      for (final pos in ['OP', 'OH', 'S', 'MB', 'Li']) {
        s.cycleTier(id, pos);
        expect(s.players.first.mainCount, 1, reason: '$pos 순환 후');
      }
    });
  });

  group('설정 변경', () {
    test('설정을 바꾸면 뽑아둔 결과가 폐기된다', () async {
      final s = await freshStore();
      s.current = const RoundResult(
        round: 1,
        games: [],
        mode: 'abc',
        prio: 'real',
        budget: 0,
      );
      s.setPrio('mix');
      expect(s.current, isNull);
    });

    test('이 종목 · 전술의 마지막 구성은 끌 수 없다', () async {
      final s = await freshStore();
      s.toggleTemplate('mb2li');
      s.toggleTemplate('mb1li');
      expect(s.allowed, isNot(contains('mb1li')));
      expect(s.allowed, contains('mb2'));
      s.toggleTemplate('mb2');
      expect(s.allowed, contains('mb2'), reason: '5-1 에 하나 남으면 유지돼야 함');
    });

    test('구성을 다시 켜면 원래 순서로 들어간다', () async {
      final s = await freshStore();
      s.toggleTemplate('mb2');
      expect(s.allowed, isNot(contains('mb2')));
      s.toggleTemplate('mb2');
      expect(
        s.allowed.indexOf('mb2') < s.allowed.indexOf('mb1li'),
        isTrue,
        reason: 'kTemplates 순서를 지켜야 표시가 흔들리지 않는다',
      );
    });

    test('전술을 바꾸면 그 전술의 구성만 쓴다', () async {
      final s = await freshStore();
      expect(s.templates.every((t) => t.tactic == '5-1'), isTrue);
      s.setTactic('6-2');
      expect(s.templates.every((t) => t.tactic == '6-2'), isTrue);
      // 6-2 는 코트에 세터가 둘이다.
      expect(s.templates.first.slots.where((sl) => sl.role == 'S').length, 2);
    });

    test('종목을 바꾸면 명단의 가능 자리도 따라간다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      expect(s.players.first.pos, ['S']);
      s.setSport('v9');
      // 9인제 자리를 안 골랐으니 '어디든'.
      expect(s.players.first.isFlex, isTrue);
      expect(s.players.first.pos, kPosBySport['v9']);
      s.setSport('v6');
      expect(s.players.first.pos, ['S']);
    });

    test('고정(📌)은 주 자리에 걸리고 다시 누르면 풀린다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main', 'OH': 'sub'});
      final id = s.players.first.id;
      s.togglePin(id);
      expect(s.players.first.pinned, 'S');
      s.togglePin(id);
      expect(s.players.first.pinned, isNull);
    });

    test('여러 명 한 번에 — 줄바꿈·쉼표로 끊어 넣는다', () async {
      final s = await freshStore();
      final n = s.addPlayers('가영, 나윤\n다온 \n\n라임');
      expect(n, 4);
      expect(s.players.map((p) => p.name), ['가영', '나윤', '다온', '라임']);
      expect(s.players.every((p) => p.isFlex), isTrue);
    });
  });

  group('확정·초기화', () {
    test('확정하면 기록이 쌓이고 라운드가 넘어간다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      s.addPlayer('나', {'OH': 'main'});
      final a = s.players[0].id, b = s.players[1].id;

      s.current = RoundResult(
        round: 1,
        mode: 'abc',
        prio: 'real',
        budget: 0,
        games: [
          GameResult(
            teams: [
              [SlotAssign(id: a, name: '가', pos: 'S')],
              const [],
            ],
            names: const ['A', 'B'],
            bench: [PlayerRef(id: b, name: '나')],
            cost: 0,
            fitGap: 0,
            nonMain: const [0, 0],
          ),
        ],
      );
      s.commit();

      expect(s.stat[a]!.play, 1);
      expect(s.stat[a]!.pos['S'], 1);
      expect(s.stat[b]!.bench, 1);
      expect(s.round, 2);
      expect(s.current, isNull);
      expect(s.pastRounds.length, 1);
      expect(s.pastRounds.first.round, 1);
    });

    test('기록 초기화는 명단을 남긴다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      s.statOf(s.players.first.id).play = 5;
      s.round = 4;
      s.pastRounds = [const PastRound(round: 1, games: [], mode: 'abc')];

      s.resetStats();

      expect(s.stat, isEmpty);
      expect(s.round, 1);
      expect(s.pastRounds, isEmpty);
      expect(s.players.length, 1, reason: '명단은 유지돼야 함');
    });

    test('선수를 지우면 그 사람 기록도 사라진다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      final id = s.players.first.id;
      s.statOf(id).play = 3;

      s.removePlayer(id);
      expect(s.players, isEmpty);
      expect(s.stat.containsKey(id), isFalse);
    });
  });

  group('파생 값', () {
    test('참석자만 present에 들어간다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      s.addPlayer('나', {'OH': 'main'});
      s.setHere(s.players[1].id, false);
      expect(s.present.map((p) => p.name), ['가']);
    });

    test('대기 인원 범위', () async {
      final s = await freshStore();
      for (var i = 0; i < 14; i++) {
        s.addPlayer('P$i', {
          'S': 'main',
          'OP': 'main',
          'OH': 'main',
          'MB': 'main',
          'Li': 'main',
        });
      }
      // 6인 템플릿이면 2명 대기, 7인 템플릿이면 0명 대기.
      expect(s.benchRange, (0, 2));
    });

    test('명단이 부족하면 진단이 이유를 알려준다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      expect(s.diagnosis.first.kind, 'short');
      expect(s.shortHanded, isTrue);
    });

    test('날짜마다 명단 · 기록이 따로 남고 다시 열어도 이어진다', () async {
      final s = await freshStore();
      expect(s.days.length, 1);
      expect(s.currentDay.date, AnchigiStore.todayStr(), reason: '처음이면 오늘 날짜');
      s.addPlayer('가', {'S': 'main'});
      s.statOf(s.players.first.id).play = 3;
      s.round = 4;
      s.editDay('2026-11-21', '정기 픽업');

      s.addDay('2026-12-27', '');
      expect(s.players, isEmpty, reason: '새 날짜는 빈 명단');
      expect(s.stat, isEmpty);
      expect(s.round, 1);
      s.addPlayer('나', {'OH': 'main'});
      await s.persist();

      final back = AnchigiStore();
      await back.load();
      expect(back.days.length, 2);
      expect(back.currentDay.date, '2026-12-27', reason: '마지막에 연 날짜가 열린다');
      expect(back.players.map((p) => p.name), ['나']);
      expect(back.sortedDays.map((d) => d.date), ['2026-11-21', '2026-12-27']);

      back.switchDay(back.sortedDays.first.id);
      expect(back.currentDay.title, '정기 픽업');
      expect(back.players.map((p) => p.name), ['가']);
      expect(back.round, 4);
      expect(back.stat[back.players.first.id]!.play, 3);

      expect(back.deleteDay(), isTrue);
      expect(back.days.length, 1);
      expect(back.players.map((p) => p.name), ['나']);
      expect(back.deleteDay(), isFalse, reason: '마지막 하나는 못 지운다');
    });

    test('새 날짜에 명단을 가져오면 자리는 그대로, 참석 · 퇴장은 새로', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      s.setHere(s.players.first.id, false);
      s.setLeave(s.players.first.id, '15:00');
      final oldId = s.dayId;

      s.addDay('2026-11-21', '', copyRoster: true);
      expect(s.players.single.tier, {'S': 'main'});
      expect(s.players.single.here, isTrue);
      expect(s.players.single.leave, isNull);

      s.switchDay(oldId);
      expect(s.players.single.here, isFalse, reason: '원래 날짜는 그대로');
    });

    test('날짜 기능 전 저장본은 날짜 미정 하나로 이어진다', () async {
      SharedPreferences.setMockInitialValues({
        'anchigi.players.v1':
            '[{"id":"pa","name":"옛사람","tier":{"S":"main"},"here":true}]',
        'anchigi.round.v1': '3',
      });
      final s = AnchigiStore();
      await s.load();
      expect(s.days.length, 1);
      expect(s.currentDay.date, '');
      expect(s.players.single.name, '옛사람');
      expect(s.round, 3);
    });

    test('이름을 바꾸면 뽑은 배치 · 지난 라운드 이름도 바뀐다', () async {
      final s = await freshStore();
      for (var i = 0; i < 12; i++) {
        s.addPlayer('P$i', {});
      }
      await s.draw();
      s.commit();
      await s.draw();
      final id = s.players.first.id;
      s.renamePlayer(id, '누룽이');

      Iterable<String> namesOf(List<GameResult> gs) => gs.expand(
        (g) => [
          ...g.teams
              .expand((t) => t)
              .where((a) => a.id == id)
              .map((a) => a.name),
          ...g.bench.where((b) => b.id == id).map((b) => b.name),
        ],
      );
      expect(s.players.first.name, '누룽이');
      expect(namesOf(s.pastRounds.first.games), everyElement('누룽이'));
      expect(namesOf(s.pastRounds.first.games), isNotEmpty);
      expect(namesOf(s.current!.games), everyElement('누룽이'));
    });

    test('껐던 구성은 다시 켜지지 않는다', () async {
      // 새 구성을 아는 저장본(6-2 를 꺼 둔 상태)은 그대로 읽어야 한다.
      SharedPreferences.setMockInitialValues({
        'anchigi.tpl.v1': '["mb2","mb1li","mb2li","v9q1","v9q2","v9q3"]',
      });
      final s = AnchigiStore();
      await s.load();
      expect(s.allowed, isNot(contains('mb2x62')));
    });

    test('5-1 구성만 있던 예전 저장본에는 새 구성을 켜 준다', () async {
      SharedPreferences.setMockInitialValues({
        'anchigi.tpl.v1': '["mb2","mb1li","mb2li"]',
      });
      final s = AnchigiStore();
      await s.load();
      expect(s.allowed, contains('mb2x62'));
      expect(s.allowed, contains('v9q2'));
    });

    test('한 종목의 주 자리를 올려도 다른 종목 주 자리는 그대로', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main', 'OH': 'sub', 'QK': 'main', 'CH': 'sub'});
      final id = s.players.first.id;
      s.setSport('v9');
      s.promoteTier(id, 'CH');

      expect(s.players.first.tier['CH'], 'main');
      expect(s.players.first.tier['QK'], 'sub');
      expect(s.players.first.tier['S'], 'main', reason: '6인제 주 자리는 그대로여야 한다');
    });

    test('망가진 백업은 지금 명단을 건드리지 않는다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      // players 는 배열이지만 그 안이 깨진 백업.
      final bad = '{"players":[{"id":1}],"stat":{}}';
      expect(s.importJson(bad), isFalse);
      expect(s.players.length, 1, reason: '실패하면 원래 명단이 남아야 한다');
      expect(s.players.first.name, '가');
    });

    test('백업을 내보내고 다시 불러온다', () async {
      final s = await freshStore();
      s.addPlayer('가', {'S': 'main'});
      s.setPrio('variety');
      s.statOf(s.players.first.id).play = 2;
      final dump = s.exportJson();

      final other = await freshStore();
      expect(other.importJson(dump), isTrue);
      expect(other.players.map((p) => p.name), ['가']);
      expect(other.prio, 'variety');
      expect(other.stat.values.first.play, 2);
      expect(other.importJson('{잘못된'), isFalse);
    });
  });

  test('쉬는 중인 경기 수는 확정한 라운드를 넘어 이어지고, 자리에 없던 경기에서 끊긴다', () async {
    final s = await freshStore();
    PastRound past(int round, List<(List<String>, List<String>)> games) =>
        PastRound(
          round: round,
          mode: 'free',
          games: [
            for (final (on, bench) in games)
              GameResult(
                teams: [
                  [for (final n in on) SlotAssign(id: n, name: n, pos: 'OH')],
                  const [],
                ],
                names: const ['A', 'B'],
                bench: [for (final n in bench) PlayerRef(id: n, name: n)],
                cost: 0,
                fitGap: 0,
                nonMain: const [0, 0],
              ),
          ],
        );
    s.pastRounds = [
      past(1, [
        (['a'], ['b', 'c']),
      ]),
      past(2, [
        (['a'], ['b', 'c']),
      ]),
    ];
    expect(s.benchStreakOf('a'), 0);
    expect(s.benchStreakOf('b'), 2, reason: '라운드가 바뀌어도 이어 센다');
    s.pastRounds.add(
      past(3, [
        (['b'], ['a']),
      ]),
    );
    expect(s.benchStreakOf('a'), 1);
    expect(s.benchStreakOf('b'), 0);
    expect(s.benchStreakOf('c'), 0, reason: '마지막 경기에 없던 사람은 쉰 게 아니다');
  });

  group('추가 기능(성별)', () {
    test('기본은 꺼져 있고, 끄고 켜도 적어 둔 값은 남는다', () async {
      final s = await freshStore();
      expect(s.useTags, isFalse);
      s.addPlayers('남/홍길동 세터 차');
      expect(s.useTags, isTrue, reason: '성별을 적어 넣으면 켠다');
      s.setUseTags(false);
      expect(s.players.single.gender, 'm');
    });

    test('일괄 추가: 성별 · 이름 · 포지션, 남는 낱말은 모두 이름', () async {
      final s = await freshStore();
      s.addPlayers('남/홍길동 세터 차\n여/김하나 레프트 백\n이둘\nAustin Chan S');
      final [a, b, c, d] = s.players;
      expect((a.name, a.gender), ('홍길동', 'm'));
      expect(a.tier, {'S9': 'main', 'S': 'main', 'CH': 'sub'});
      expect((b.name, b.gender), ('김하나', 'f'));
      expect(b.tier, {'L9': 'main', 'OH': 'main', 'BK': 'sub'});
      expect((c.name, c.isFlex), ('이둘', true));
      expect(d.name, 'Austin Chan');
    });

    test('경기 종류 · 성별 · 팀 인원이 저장과 백업에 남는다', () async {
      final s = await freshStore();
      s.setUseTags(true);
      s.addPlayer('가', {});
      final id = s.players.single.id;
      s.cycleGender(id);
      s.cycleGender(id);
      s.cycleGameKind(2);
      s.setTeamCount(1, 7);
      s.setTeamCount(0, 1);
      await s.persist();
      final back = AnchigiStore();
      await back.load();
      final other = await freshStore();
      expect(other.importJson(s.exportJson()), isTrue);
      for (final x in [back, other]) {
        expect(x.useTags, isTrue);
        expect([for (var i = 0; i < 3; i++) x.kindOf(i)], ['', '', 'm']);
        expect(x.teamCounts, [9, 7]);
        expect(x.players.single.gender, 'f');
      }
      s.cycleGender(id);
      expect(s.players.single.gender, null);
    });

    test('웹 저장본의 빈 순번(null)도 읽는다', () async {
      SharedPreferences.setMockInitialValues({
        'anchigi.gkinds.v1': '[null,"m","엉뚱"]',
        'anchigi.tsize.v1': '[1,"8"]',
      });
      final s = AnchigiStore();
      await s.load();
      expect(s.gameKinds, ['', 'm', '']);
      expect(s.teamCounts, [9, 9]);
    });
  });

  group('뽑아 둔 배치 · 같이 뛴 기록', () {
    Future<AnchigiStore> withRoster(int n) async {
      final s = await freshStore();
      for (var i = 0; i < n; i++) {
        s.addPlayer('P$i', {});
      }
      return s;
    }

    test('뽑아 둔 배치는 앱을 다시 켜도 남아 있고, 확정하면 기록에 쌓인다', () async {
      final s = await withRoster(12);
      await s.draw();
      expect(s.current, isNotNull);

      // 앱이 꺼졌다 켜진 셈 — 저장소를 새로 읽는다.
      final back = AnchigiStore();
      await back.load();
      expect(back.current, isNotNull, reason: '확정 전 배치가 날아가면 안 된다');
      expect(back.current!.round, 1);
      back.commit();
      expect(back.round, 2);
      expect(back.stat.values.every((x) => x.play > 0), isTrue);
    });

    test('날짜를 오가도 그 날짜에 뽑아 둔 배치가 남는다', () async {
      final s = await withRoster(12);
      await s.draw();
      final first = s.dayId;
      s.addDay('2026-12-27', '');
      expect(s.current, isNull);
      s.switchDay(first);
      expect(s.current, isNotNull);
    });

    test('설정을 바꾸면 뽑아 둔 배치는 저장본에서도 사라진다', () async {
      final s = await withRoster(12);
      await s.draw();
      s.setNGames(2);
      await s.persist();
      final back = AnchigiStore();
      await back.load();
      expect(back.current, isNull);
    });

    test('확정하면 같은 팀으로 뛴 횟수가 쌓인다', () async {
      final s = await withRoster(12);
      await s.draw();
      final g = s.current!.games.first;
      final a = g.teams[0][0].id, b = g.teams[0][1].id, c = g.teams[1][0].id;
      s.commit();
      expect(s.stat[a]!.mates[b], greaterThanOrEqualTo(1));
      // 다른 팀이었던 경기는 세지 않는다 — 세 경기 내내 상대였을 수도 있다.
      final together = s.stat[a]!.mates[c] ?? 0;
      expect(together, lessThan(3 + 1));

      await s.persist();
      final back = AnchigiStore();
      await back.load();
      expect(back.stat[a]!.mates[b], s.stat[a]!.mates[b], reason: '저장 왕복');
    });

    test('☕ 첫 경기 쉬기는 저장된다', () async {
      final s = await withRoster(1);
      s.toggleRestFirst(s.players.first.id);
      await s.persist();
      final back = AnchigiStore();
      await back.load();
      expect(back.players.first.restFirst, isTrue);
    });
  });

  group('뽑은 배치에서 사람 바꾸기', () {
    Future<AnchigiStore> drawn() async {
      final s = await freshStore();
      s.setMode('free');
      s.setNGames(1);
      for (var i = 0; i < 15; i++) {
        s.addPlayer('P$i', {});
      }
      await s.draw();
      expect(s.current!.games.single.bench, isNotEmpty);
      s.setEditing(true);
      return s;
    }

    SeatRef at(int team, int index) => (team: team, index: index);

    test('대기와 바꾸면 자리는 그대로고, 기록은 바꾼 배치로 쌓인다', () async {
      final s = await drawn();
      final g = s.current!.games.single;
      final out = g.teams[0][2], inn = g.bench.first;
      s.tapSeat(0, at(0, 2));
      s.tapSeat(0, at(benchTeam, 0));
      final n = s.current!.games.single;
      expect(n.teams[0][2].id, inn.id);
      expect((n.teams[0][2].pos, n.teams[0][2].zone), (out.pos, out.zone));
      expect(n.bench.first.id, out.id);
      expect(n.edited, isTrue);
      expect(GameResult.fromJson(n.toJson()).edited, isTrue);

      s.commit();
      expect(s.editing, isFalse);
      expect((s.stat[inn.id]!.play, s.stat[inn.id]!.pos[out.pos]), (1, 1));
      expect((s.stat[out.id]!.play, s.stat[out.id]!.bench), (0, 1));
      expect(s.stat[out.id]!.mates, isEmpty);
    });

    test('두 팀끼리 바꾸고, 대기로 빼고, 빈자리를 채우고, 되돌린다', () async {
      final s = await drawn();
      final before = s.current!.games.single;
      GameResult now() => s.current!.games.single;
      s.tapSeat(0, at(0, 0));
      s.tapSeat(0, at(1, 3));
      expect(now().teams[0][0].id, before.teams[1][3].id);
      expect(now().teams[1][3].id, before.teams[0][0].id);

      s.tapSeat(0, at(0, 1));
      s.tapSeat(0, at(benchTeam, -1));
      expect(now().teams[0][1].empty, isTrue);
      expect(now().need[0], [before.teams[0][1].pos]);
      expect(now().bench.last.id, before.teams[0][1].id);

      s.tapSeat(0, at(benchTeam, 0));
      s.tapSeat(0, at(0, 1));
      expect(now().need[0], isEmpty);
      expect(now().bench.length, before.bench.length);
      final ids = [
        for (final t in now().teams)
          for (final x in t) x.id,
        for (final b in now().bench) b.id,
      ];
      expect(ids.toSet().length, 15);

      for (var i = 0; i < 3; i++) {
        expect(s.canUndoEdit, isTrue);
        s.undoEdit();
      }
      expect(s.canUndoEdit, isFalse);
      expect(jsonEncode(now().toJson()), jsonEncode(before.toJson()));
    });

    test('같은 자리를 다시 누르면 취소, 다시 뽑으면 바꾸기가 끝난다', () async {
      final s = await drawn();
      s.tapSeat(0, at(benchTeam, -1));
      expect(s.editPick, isNull, reason: '뺄 사람을 먼저 골라야 한다');
      s.tapSeat(0, at(0, 0));
      s.tapSeat(0, at(0, 0));
      expect(s.editPick, isNull);
      expect(s.canUndoEdit, isFalse);
      await s.draw();
      expect(s.editing, isFalse);
    });

    test('고르지 않은 자리에 서면 알려 준다', () async {
      final s = await drawn();
      final a = s.current!.games.single.teams[0][0];
      expect(s.offSeats(s.current!.games.single), isEmpty);
      s.players.firstWhere((q) => q.id == a.id)
        ..tier = {a.pos == 'S' ? 'OH' : 'S': 'main'}
        ..normalize();
      expect(s.offSeats(s.current!.games.single).single.id, a.id);
    });
  });
}
