// anchigi_solver.dart — 라운드 배치 솔버. 원본 anchigi.html의 CSP 백트래킹 이식.
// 순수 Dart(Flutter import 금지) — compute()로 Isolate에서 돌리기 위함.
//
// 원본과 의도적으로 다른 점(결과에 영향 있음):
//  1) 후보 정렬 jitter: 원본은 comparator 안에서 매번 Math.random()을 호출해
//     비추이적 비교를 만든다. Dart의 sort는 그런 comparator에 취약하므로
//     후보별로 (비용 + 난수*1.6) 키를 한 번 계산해 정렬한다.
//  2) 코어 배정을 Player 객체 변이(p.core) 대신 Map<String,int>로 관리한다.
import 'dart:math';

import '../../models/anchigi/anchigi_constants.dart';
import '../../models/anchigi/anchigi_player.dart';
import '../../models/anchigi/anchigi_round.dart';
import '../../models/anchigi/anchigi_schedule.dart';

/// 배치가 불가능한 이유. 문자열 조립은 UI(i18n) 쪽에서 한다.
class InfeasibleReason {
  /// 'short' | 'only' | 'few' | 'abc' | 'generic'
  final String kind;
  final Map<String, String> params;

  const InfeasibleReason(this.kind, [this.params = const {}]);
}

/// 솔버 입력 묶음. compute()로 Isolate에 넘길 수 있도록 평범한 객체만 담는다.
class SolveRequest {
  final List<AnchigiPlayer> present;
  final Map<String, AnchigiStat> stat;
  final int round;
  final int nGames;
  final String mode;
  final String prio;
  final String sport;

  /// 6인제 전술('5-1'|'6-2').
  final String tactic;

  /// 팀당 실험 자리 수. null이면 우선순위의 기본값.
  final int? flexSlots;

  /// 신청 포지션 다 해보기 — 각자 고른 주 · 가능 자리를 그날 한 번씩은 서 보게 한다.
  final bool tryAll;
  final List<String> allowed;
  final AnchigiSchedule schedule;

  /// 경기 순번마다 '' 혼성 · 'm' 남자겜 · 'f' 여자겜. 자유 편성에서만 쓴다.
  final List<String> gameKinds;

  /// 9인제 자유 편성의 팀별 인원 [A, B]. 9 면 포메이션 그대로.
  final List<int> teamSizes;

  /// 자리에 없던 경기 수(id → 횟수). 늦게 왔거나 빠진 경기. 없으면 0.
  final Map<String, int> missed;

  /// 확정한 경기까지 이어서 몇 경기째 쉬는 중인지(id → 횟수). 없으면 0.
  final Map<String, int> benchStreak;

  const SolveRequest({
    required this.present,
    required this.stat,
    required this.round,
    required this.nGames,
    required this.mode,
    required this.prio,
    this.sport = 'v6',
    this.tactic = '5-1',
    this.flexSlots,
    this.tryAll = false,
    required this.allowed,
    required this.schedule,
    this.benchStreak = const {},
    this.gameKinds = const [],
    this.teamSizes = const [kTeamSizeMax, kTeamSizeMax],
    this.missed = const {},
  });

  /// 하루치를 뽑을 때 라운드마다 이어 가는 값만 바꾼다.
  SolveRequest copyWith({
    Map<String, AnchigiStat>? stat,
    int? round,
    Map<String, int>? missed,
    Map<String, int>? benchStreak,
  }) => SolveRequest(
    present: present,
    stat: stat ?? this.stat,
    round: round ?? this.round,
    nGames: nGames,
    mode: mode,
    prio: prio,
    sport: sport,
    tactic: tactic,
    flexSlots: flexSlots,
    tryAll: tryAll,
    allowed: allowed,
    schedule: schedule,
    gameKinds: gameKinds,
    teamSizes: teamSizes,
    missed: missed ?? this.missed,
    benchStreak: benchStreak ?? this.benchStreak,
  );
}

/// compute() 진입점. 배치에 실패하면 null.
RoundResult? solveRoundIsolate(SolveRequest req) =>
    AnchigiSolver(req).solveRound();

/// 스냅샷 한 명분(원본 sc[id]).
class _Snap {
  int play;
  int bench;

  /// 자리에 없던 경기 수.
  int missed;

  /// 출전 · 대기 몫 — 없던 경기를 남들 평균만큼 뛰고 쉰 것으로 친 값(_refreshAvg).
  double load = 0;
  double benchLoad = 0;

  /// 연달아 대기한 횟수. 앞 라운드에서 이어받고, 뛰면 0으로 돌아간다.
  int bstreak;
  final bool early;
  final Map<String, int> fit;
  final Map<String, int> pos;

  /// 고정(📌)한 자리. 없으면 null.
  final String? pin;

  /// ☕ 라운드 첫 경기는 쉬고 싶은 사람.
  final bool restFirst;

  /// 지금 풀고 있는 경기에서 쉬기를 바라는지(restFirst 이고 첫 경기).
  bool restNow = false;

  /// 같은 팀으로 뛴 경기 수(상대 id → 횟수). 라운드 안에서도 경기마다 늘어난다.
  final Map<String, int> mates;

  _Snap({
    required this.play,
    required this.bench,
    required this.early,
    required this.fit,
    required this.pos,
    required this.mates,
    this.pin,
    this.restFirst = false,
    this.bstreak = 0,
    this.missed = 0,
  });
}

/// 스냅샷 전체(원본 sc + sc.__avgPlay).
class _Sc {
  final Map<String, _Snap> byId;
  double avgPlay = 0;

  _Sc(this.byId);
}

/// 채워야 할 자리 하나.
class _Slot {
  final int team;

  /// 이 자리에 필요한 역할.
  final String pos;

  /// 이 자리에 들어올 수 있는 코어 번호. null이면 제한 없음.
  final List<int>? allow;

  /// 코트에서 이 자리가 어디인지(존 · 이름 · 코트 밖).
  final SeatSlot def;

  const _Slot(this.team, this.pos, this.allow, this.def);
}

class _Assign {
  final String id;
  final String name;
  final String pos;
  final int team;
  final SeatSlot def;

  /// 사람이 없어 비워 둔 자리.
  final bool empty;

  /// 다 해보기의 A · B · C 에서 쉬는 코어에서 데려온 사람.
  final bool borrowed;

  const _Assign(
    this.id,
    this.name,
    this.pos,
    this.team,
    this.def, {
    this.empty = false,
    this.borrowed = false,
  });
}

/// 이번 경기의 성별 규칙(자유 편성 전용).
class _Rule {
  /// 먼저 채울 성별 'm' | 'f'. 없으면 빈 문자열.
  final String kind;

  /// 반드시 코트에 서야 하는 먼저 채울 성별 인원.
  final Set<String> must;

  /// 먼저 채울 성별의 팀당 최대 인원(양 팀 같은 수). null 이면 맞추지 않는다.
  final int? cap;

  const _Rule({this.kind = '', this.must = const {}, this.cap});

  bool isKind(AnchigiPlayer p) => kind.isNotEmpty && p.gender == kind;
}

class AnchigiSolver {
  final List<AnchigiPlayer> present;
  final Map<String, AnchigiStat> stat;
  final int round;
  final int nGames;
  final String mode;
  final String prio;
  final String sport;
  final String tactic;
  final int? flexSlots;
  final bool tryAll;
  final List<String> allowed;
  final AnchigiSchedule schedule;
  final Map<String, int> benchStreak;
  final List<String> gameKinds;
  final List<int> teamSizes;
  final Map<String, int> missed;
  final Random _rnd = Random();

  /// 이번 뽑기에서 실제로 쓴 비주 예산(완화 여부 판단용).
  int usedBudget = 0;

  /// 고정(📌)을 지키는 중인지. 다 지킬 수 없을 때만 false 가 된다.
  bool _pinsOn = true;

  /// 이번 뽑기에서 고정을 풀었는지 / A · B · C 를 포기했는지.
  bool pinsRelaxed = false;
  bool abcFellBack = false;

  /// 지금 푸는 경기의 성별 규칙. 없으면 null.
  _Rule? _rule;

  /// ABC 모드 코어 배정 결과(원본의 p.core 대체).
  Map<String, int> _coreOf = {};

  AnchigiSolver(SolveRequest req)
    : present = req.present,
      stat = req.stat,
      round = req.round,
      nGames = req.nGames,
      mode = req.mode,
      prio = req.prio,
      sport = req.sport,
      tactic = req.tactic,
      flexSlots = req.flexSlots,
      tryAll = req.tryAll,
      allowed = req.allowed,
      schedule = req.schedule,
      benchStreak = req.benchStreak,
      gameKinds = req.gameKinds,
      teamSizes = req.teamSizes,
      missed = req.missed {
    // 자리 판정이 종목을 따라가도록 맞춰 둔다(스토어가 이미 맞췄어도 안전하게).
    for (final p in present) {
      p.sport = sport;
    }
  }

  PrioWeights get _f => prioOf(prio);

  List<String> get _seats => posOfSport(sport);

  /// 이 종목에서 '세터' 자리를 가리키는 키.
  String get _setterKey => sport == 'v9' ? 'S9' : 'S';

  int get _budStart {
    final v = flexSlots ?? _f.flex;
    return max(0, min(v, kMaxBudget));
  }

  AnchigiStat _st(String id) => stat[id] ?? AnchigiStat();

  // ── 템플릿 ────────────────────────────────────────────────────────────────

  List<AnchigiTemplate> _tpls() {
    final mine = templatesOfSport(sport, tactic);
    final r = mine.where((t) => allowed.contains(t.id)).toList();
    return r.isEmpty ? [mine.first] : r;
  }

  List<int> _sizes() {
    final s = _tpls().map((t) => t.size).toSet().toList()..sort();
    return s;
  }

  /// 이 팀(0 · 1)이 쓸 구성. 9인제 자유 편성에서 인원을 줄였을 때만 두 팀이 달라진다.
  /// 속공은 고른 포메이션의 속공 수를 넘기지 않는다.
  List<AnchigiTemplate> _tplsFor(int team) {
    final n = teamSizes[team];
    if (sport != 'v9' || mode != 'free' || n >= kTeamSizeMax) return _tpls();
    int quicks(AnchigiTemplate t) =>
        t.slots.where((s) => s.role == 'QK').length;
    final maxQ = _tpls().map(quicks).reduce(max);
    return [
      for (final t in kSmallTemplates)
        if (t.size == n && quicks(t) <= maxQ) t,
    ];
  }

  /// 이 팀의 가장 적은 · 많은 인원.
  (int, int) _teamSpan(int team) {
    final z = _tplsFor(team).map((t) => t.size);
    return (z.reduce(min), z.reduce(max));
  }

  List<AnchigiTemplate> _tplsOfSize(int sz) =>
      _tpls().where((t) => t.size == sz).toList();

  // ── 시간 ──────────────────────────────────────────────────────────────────

  bool _isEarly(AnchigiPlayer p) {
    final l = parseTime(p.leave), e = parseTime(schedule.end);
    return l != null && e != null && l < e;
  }

  /// 이 경기 시작 전에 와서 끝날 때까지 남아 있는 사람만.
  List<AnchigiPlayer> _availForGame(List<AnchigiPlayer> pool, int rnd, int gi) {
    final ge = schedule.gameEndMin(rnd, gi, nGames);
    return pool.where((p) {
      if (_notYet(p, rnd, gi)) return false;
      if (p.leave == null || p.leave!.isEmpty) return true;
      final l = parseTime(p.leave);
      return l == null || l >= ge;
    }).toList();
  }

  /// 이 경기가 시작할 때 아직 안 온 사람인지.
  bool _notYet(AnchigiPlayer p, int rnd, int gi) {
    final c = parseTime(p.come);
    return c != null && c > schedule.gameStartMin(rnd, gi, nGames);
  }

  /// 이 경기에 없는 사람들.
  List<PlayerRef> _absent(
    List<AnchigiPlayer> pool,
    List<AnchigiPlayer> avail,
    int gi,
  ) => [
    for (final p in pool)
      if (!avail.contains(p))
        PlayerRef(id: p.id, name: p.name, late: _notYet(p, round, gi)),
  ];

  // ── 점수 ──────────────────────────────────────────────────────────────────

  _Sc _snapshot(List<AnchigiPlayer> pool) {
    final by = <String, _Snap>{};
    for (final p in pool) {
      final s = _st(p.id);
      by[p.id] = _Snap(
        play: s.play,
        bench: s.bench,
        early: _isEarly(p),
        fit: {for (final q in _seats) q: p.fitOf(q)},
        pos: {for (final q in _seats) q: s.pos[q] ?? 0},
        mates: Map<String, int>.from(s.mates),
        pin: _pinsOn ? p.pinned : null,
        restFirst: p.restFirst,
        bstreak: benchStreak[p.id] ?? 0,
        missed: missed[p.id] ?? 0,
      );
    }
    final sc = _Sc(by);
    _refreshAvg(sc);
    return sc;
  }

  /// 이 경기에서 ☕ 쉬기를 바라는 사람 표시 — 라운드의 첫 경기만.
  void _markRest(_Sc sc, int gi) {
    for (final s in sc.byId.values) {
      s.restNow = s.restFirst && gi == 0;
    }
  }

  /// 같은 팀 짝들의 누적 횟수 합. 늘 같이 뛴 사람끼리 또 묶일수록 커진다.
  double _mateCost(_Sc sc, Iterable<String> ids) {
    final l = ids.toList();
    var c = 0.0;
    for (var i = 0; i < l.length; i++) {
      final m = sc.byId[l[i]]?.mates;
      if (m == null) continue;
      for (var j = i + 1; j < l.length; j++) {
        c += m[l[j]] ?? 0;
      }
    }
    return c * _f.mateW;
  }

  /// 경기가 끝날 때마다 출전 몫(load)과 그 평균을 다시 잰다.
  /// 출전은 총 경기 수가 아니라 '있었던 경기 중 뛴 비율'로 맞춘다. 없던 경기는 남들이
  /// 평균 뛴 만큼 이미 뛴 것으로 쳐서, 늦게 온 사람이 남은 경기에 몰려 들어가지 않게
  /// 한다. (웹과 같음)
  void _refreshAvg(_Sc sc) {
    if (sc.byId.isEmpty) {
      sc.avgPlay = 0;
      return;
    }
    var play = 0, seen = 0;
    for (final s in sc.byId.values) {
      play += s.play;
      seen += s.play + s.bench;
    }
    final rate = seen == 0 ? 0.0 : play / seen;
    var sum = 0.0;
    for (final s in sc.byId.values) {
      s.load = s.play + s.missed * rate;
      s.benchLoad = s.bench + s.missed * (1 - rate);
      sum += s.load;
    }
    sc.avgPlay = sum / sc.byId.length;
  }

  /// 이 자리가 그 사람이 신청한(주 · 가능) 자리인데 그날 아직 안 서 봤는지.
  /// 신청 자리가 하나뿐인 사람(세터만 등)은 뛰면 늘 그 자리라 따질 필요가 없다 —
  /// 그 사람에게도 값을 주면 첫 경기에서 자리를 내줄 이유가 사라진다. (웹과 같음)
  bool _untried(_Snap s, String pos) {
    if (!tryAll || (s.fit[pos] ?? 0) < 1 || (s.pos[pos] ?? 0) > 0) {
      return false;
    }
    return s.fit.values.where((v) => v >= 1).length >= 2;
  }

  /// 주 자리가 아니면 실험 자리 예산을 쓴다. 다 해보기에서는 신청한 자리(주 · 가능)를
  /// 모두 제 자리로 보고 도전 자리만 예산을 쓴다 — 예산에 막히면 누가 안 서 본 자리로
  /// 옮길 때 그 빈자리를 메울 사람이 가능 자리로 못 옮겨 옵션이 소용없어진다. (웹과 같음)
  bool _countsNM(AnchigiPlayer p, String pos) {
    final t = p.tierOf(pos);
    return tryAll ? (t != 'main' && t != 'sub') : t != 'main';
  }

  /// 다 해보기의 A · B · C: 쉬는 코어(allow 의 둘째)에서 데려온 사람인지.
  bool _borrowedOf(AnchigiPlayer p, _Slot sl) =>
      tryAll && sl.allow != null && sl.allow![0] != _coreOf[p.id];

  /// 이 선수를 이 자리에 앉히는 비용. 낮을수록 먼저 뽑힌다.
  double _slotCost(
    String id,
    String pos,
    _Sc sc,
    int nOpt, [
    bool borrowed = false,
  ]) {
    final s = sc.byId[id]!;
    final f = _f;
    var c = s.load * f.playW;
    // 적합도: 주 자리면 0, 가능이면 fitW, 도전이면 2×fitW.
    c += (2 - (s.fit[pos] ?? 0)) * f.fitW;
    // 포지션 선택지가 적은 사람일수록 비용이 낮아 먼저 자리를 잡는다.
    c -= (_seats.length - nOpt) * 1.0;
    if (s.early) c -= kEarlySlotBonus;
    c -= s.bstreak * kBenchStreakSlotBonus;
    // 고정한 자리면 크게 깎아, 그 사람이 실제로 그 자리에 들어가게 한다.
    if (s.pin != null && s.pin == pos) c -= kPinSlotBonus;
    // ☕ 이번 경기는 쉬고 싶은 사람 — 다른 사람으로 못 채울 때만 들어간다.
    if (s.restNow) c += kRestFirstCost;
    if (_untried(s, pos)) c -= kTryAllBonus;
    if (borrowed) c += kTryBorrowCost;
    if (nOpt > 1) {
      final cnt = s.pos[pos] ?? 0;
      c += cnt * f.varietyW;
      // 6인제 센터는 한 팀에 두 자리라 같은 사람이 연달아 걸리기 쉽다.
      if (pos == 'MB' && sport == 'v6') c += (s.pos['MB'] ?? 0) * f.varietyW;
      if (cnt == 0) c -= f.newBonus;
    }
    if (pos == _setterKey &&
        nOpt == 1 &&
        s.load >= sc.avgPlay + kSetterOveruseN) {
      // 세터 전용인데 많이 뛰었으면 다른 사람이 세터를 볼 여지를 준다.
      c += (s.load - sc.avgPlay) * 3.0;
    }
    return c;
  }

  double _benchCost(String id, _Sc sc, double avgPlay) {
    final s = sc.byId[id]!;
    return (avgPlay - s.load) * 3.5 +
        s.benchLoad * 4.0 +
        s.bstreak * kBenchStreakPenalty +
        (s.early ? kEarlyBenchPenalty : 0.0) +
        (s.pin != null ? kPinSlotBonus : 0.0) -
        (s.restNow ? kRestFirstCost : 0.0);
  }

  /// 배치 하나를 완성된 경기 결과로. 대기 비용과 팀 균형까지 합산한다.
  GameResult _finish(
    List<AnchigiPlayer> pool,
    _Sc sc,
    List<_Assign?> assign,
    List<String> teamNames, [
    List<String>? tplIds,
  ]) {
    final teams = <List<SlotAssign>>[[], []];
    final need = <List<String>>[[], []];
    final used = <String>{};
    final capOf = {for (final q in pool) q.id: q.pos.length};
    var cost = 0.0;

    for (final a in assign) {
      if (a == null) continue;
      if (a.empty) {
        // 사람이 없어 비운 자리 — 코트에 '(필요)' 로 남는다.
        teams[a.team].add(
          SlotAssign.needed(
            a.pos,
            zone: a.def.zone,
            label: a.def.label,
            off: a.def.off,
          ),
        );
        need[a.team].add(a.pos);
        cost += kEmptySlotCost;
        continue;
      }
      teams[a.team].add(
        SlotAssign(
          id: a.id,
          name: a.name,
          pos: a.pos,
          zone: a.def.zone,
          label: a.def.label,
          off: a.def.off,
        ),
      );
      used.add(a.id);
      cost += _slotCost(a.id, a.pos, sc, capOf[a.id] ?? 1, a.borrowed);
    }
    // 빈자리는 두 팀에 고르게 — 한쪽만 텅 빈 코트를 막는다.
    cost += (need[0].length - need[1].length).abs() * kEmptySlotCost * 0.5;

    final bench = pool
        .where((q) => !used.contains(q.id))
        .map((q) => PlayerRef(id: q.id, name: q.name))
        .toList();

    // 주의: 대기 비용의 평균은 이 경기의 present 기준으로 따로 구한다.
    // slotCost의 sc.avgPlay(라운드 단위)와는 다른 값이며 원본도 그렇다.
    var avg = 0.0;
    for (final q in pool) {
      avg += sc.byId[q.id]!.load;
    }
    if (pool.isNotEmpty) avg /= pool.length;
    for (final b in bench) {
      cost += _benchCost(b.id, sc, avg);
    }

    final fitSum = [0.0, 0.0];
    final nOn = [0, 0];
    final nonMain = [0, 0];
    for (final a in assign) {
      if (a == null || a.empty) continue;
      final fv = sc.byId[a.id]!.fit[a.pos] ?? 0;
      fitSum[a.team] += fv;
      nOn[a.team]++;
      if (fv < 2) nonMain[a.team]++;
    }
    final gap =
        (fitSum[0] / (nOn[0] == 0 ? 1 : nOn[0]) -
                fitSum[1] / (nOn[1] == 0 ? 1 : nOn[1]))
            .abs();
    cost += gap * _f.balanceW * 6;

    // 성별을 정해 둔 사람은 양 팀에 고르게 — 혼성 경기에서도 한쪽에 몰리지 않게.
    final genderOf = {for (final q in pool) q.id: q.gender};
    for (final g in const ['m', 'f']) {
      final cnt = [
        for (final team in teams)
          team.where((a) => !a.empty && genderOf[a.id] == g).length,
      ];
      cost += (cnt[0] - cnt[1]).abs() * 4.0;
    }

    // 늘 같이 뛴 사람끼리만 한 팀이 되지 않게.
    for (var tm = 0; tm < 2; tm++) {
      cost += _mateCost(sc, teams[tm].where((a) => !a.empty).map((a) => a.id));
    }

    return GameResult(
      teams: teams,
      names: teamNames,
      bench: bench,
      cost: cost,
      fitGap: gap,
      nonMain: nonMain,
      need: need,
      tpls: tplIds,
    );
  }

  /// 이 인원으로 최대 몇 자리까지 채울 수 있나 — 이분 매칭.
  /// 티어 · 예산 · 고정은 보지 않는다. '가능 자리'만으로 따진다.
  int _maxFillable(List<AnchigiPlayer> pool, List<_Slot> slots) {
    final matchOf = List<int?>.filled(slots.length, null);
    var n = 0;

    bool tryFill(int pi, Set<int> seen) {
      for (var k = 0; k < slots.length; k++) {
        if (seen.contains(k)) continue;
        if (!pool[pi].pos.contains(slots[k].pos)) continue;
        seen.add(k);
        final held = matchOf[k];
        if (held == null || tryFill(held, seen)) {
          matchOf[k] = pi;
          return true;
        }
      }
      return false;
    }

    for (var i = 0; i < pool.length; i++) {
      if (tryFill(i, <int>{})) n++;
    }
    return n;
  }

  /// 비워 둘 수 있는 자리 수 = 아무리 잘 배치해도 못 채우는 자리 수.
  /// 인원이 모자란 경우뿐 아니라 '그 자리를 볼 사람이 자리 수보다 적은' 경우도
  /// 여기서 잡힌다(세터 가능자가 한 명인데 코트에 세터 자리가 둘인 경우 등).
  int _emptyAllowance(List<AnchigiPlayer> pool, List<_Slot> slots) =>
      slots.length - _maxFillable(pool, slots);

  // ── 탐색 ──────────────────────────────────────────────────────────────────

  List<_Slot> _mkSlots(
    AnchigiTemplate a,
    AnchigiTemplate b, [
    List<int>? allowA,
    List<int>? allowB,
  ]) => [
    for (final d in a.slots) _Slot(0, d.role, allowA, d),
    for (final d in b.slots) _Slot(1, d.role, allowB, d),
  ];

  /// MRV 백트래킹. 해를 못 찾거나 노드 한도를 넘으면 null.
  List<_Assign?>? _search(
    List<AnchigiPlayer> pool,
    _Sc sc,
    List<_Slot> slots,
    List<Set<String>>? must,
    int nodeCap,
    int? slotBudget, [
    int maxEmpty = 0,
    bool Function(AnchigiPlayer, _Slot, int)? gate,
  ]) {
    final n = slots.length;
    final used = <String>{};
    final assign = List<_Assign?>.filled(n, null);
    var nodes = 0;
    final left = [0, 0];
    final need = [0, 0];
    final nm = [0, 0];
    final maxNM = slotBudget ?? 99;
    var emptyLeft = maxEmpty;

    for (final s in slots) {
      left[s.team]++;
    }
    final size = List<int>.from(left); // 팀별 자리 수
    if (must != null) {
      for (final p in pool) {
        if (must[0].contains(p.id)) {
          need[0]++;
        } else if (must[1].contains(p.id)) {
          need[1]++;
        }
      }
    }

    // 자유 편성의 팀 고정 — A · B 만 있다. C 로 지정한 사람은 여기서는 자동이다
    // (A · B · C 고정에서는 코어를 나눌 때 이미 지켰다).
    final teamPin = <String, int>{};
    if (slots.first.allow == null) {
      for (final p in pool) {
        final tm = _pinTeamOf(p);
        if (tm == 0 || tm == 1) teamPin[p.id] = tm!;
      }
    }

    // 성별 규칙의 진행 상황.
    final rule = _rule;
    final kindCnt = [0, 0]; // 팀별로 넣은 먼저 채울 성별 인원
    var mustLeft = 0; // 아직 못 넣은 '반드시 출전' 인원
    final teamMust = [0, 0]; // 그중 팀을 고정해 둔 인원
    if (rule != null) {
      for (final p in pool) {
        if (!rule.must.contains(p.id)) continue;
        mustLeft++;
        final tm = teamPin[p.id];
        if (tm != null) teamMust[tm]++;
      }
    }

    /// 사람을 넣거나([d] 1) 뺄 때([d] -1) 규칙 진행 상황을 맞춘다.
    void onAssign(AnchigiPlayer p, int tm, int d) {
      if (rule == null) return;
      if (rule.isKind(p)) kindCnt[tm] += d;
      if (!rule.must.contains(p.id)) return;
      mustLeft -= d;
      if (teamPin.containsKey(p.id)) teamMust[tm] -= d;
    }

    /// 남은 자리로는 규칙을 지킬 수 없는지(가지치기).
    bool ruleDead() {
      if (rule == null) return false;
      if (mustLeft > left[0] + left[1]) return true;
      final cap = rule.cap;
      if (cap != null && mustLeft > 2 * cap - kindCnt[0] - kindCnt[1]) {
        return true;
      }
      return teamMust[0] > left[0] || teamMust[1] > left[1];
    }

    bool ok(AnchigiPlayer p, _Slot sl) {
      if (used.contains(p.id)) return false;
      if (!p.pos.contains(sl.pos)) return false;
      if (sl.allow != null && !sl.allow!.contains(_coreOf[p.id])) return false;
      if (must != null && must[1 - sl.team].contains(p.id)) return false;
      if (gate != null && !gate(p, sl, size[sl.team])) return false;
      // 먼저 채울 성별은 양 팀 같은 수 · 팀을 고정한 사람은 그 팀에만.
      final cap = rule?.cap;
      if (cap != null && rule!.isKind(p) && kindCnt[sl.team] >= cap) {
        return false;
      }
      final tp = teamPin[p.id];
      if (tp != null && tp != sl.team) return false;
      // 고정(📌)한 사람은 고정한 자리에만 선다.
      final pn = sc.byId[p.id]?.pin;
      if (pn != null && pn != sl.pos) return false;
      if (_countsNM(p, sl.pos) && nm[sl.team] >= maxNM) return false;
      return true;
    }

    bool bt(int depth) {
      // 코어 인원이 남은 자리보다 많으면 가망 없음.
      // 이 검사는 depth==N보다 먼저 와야 마지막 슬롯에서 코어가 대기로 새지 않는다.
      if (must != null && (need[0] > left[0] || need[1] > left[1])) {
        return false;
      }
      if (ruleDead()) return false;
      if (depth == n) return true;
      if (++nodes > nodeCap) return false;

      // MRV: 채울 수 있는 후보가 가장 적은 자리부터.
      var bi = -1;
      List<AnchigiPlayer>? bc;
      var ties = 0;
      for (var k = 0; k < n; k++) {
        if (assign[k] != null) continue;
        final c = <AnchigiPlayer>[];
        for (final q in pool) {
          if (ok(q, slots[k])) c.add(q);
        }
        // 후보 수가 같은 자리끼리는 고르게 무작위로 고른다(저수지 표집).
        // 앞에서부터 차례로 고르면 팀 A 자리가 먼저 차서, 인원이 모자랄 때
        // 빈자리가 한쪽 팀에만 몰린다.
        if (bc == null || c.length < bc.length) {
          bi = k;
          bc = c;
          ties = 1;
        } else if (c.length == bc.length) {
          ties++;
          if (_rnd.nextDouble() * ties < 1) {
            bi = k;
            bc = c;
          }
        }
        if (c.isEmpty) break;
      }
      if (bc == null) return false;
      if (bc.isEmpty) {
        // 이 자리를 볼 사람이 없다 — 비워 둘 여유가 있으면 '(필요)' 로 남긴다.
        if (emptyLeft <= 0) return false;
        final etm = slots[bi].team;
        emptyLeft--;
        left[etm]--;
        assign[bi] = _Assign(
          '',
          '',
          slots[bi].pos,
          etm,
          slots[bi].def,
          empty: true,
        );
        if (bt(depth + 1)) return true;
        emptyLeft++;
        left[etm]++;
        assign[bi] = null;
        return false;
      }

      // 싼 후보부터, 다만 매번 다른 결과가 나오도록 난수를 섞는다.
      // 이미 이 팀에 들어간 사람과 같이 뛴 횟수도 비용에 넣어, 후보를 고를 때부터
      // 늘 같이 뛴 짝을 피한다(끝난 배치를 비교만 해선 섞이는 힘이 약했다).
      final slot = slots[bi];
      final mates = [
        for (final a in assign)
          if (a != null && !a.empty && a.team == slot.team) a.id,
      ];
      double mateKey(String id) {
        if (mates.isEmpty) return 0;
        final m = sc.byId[id]?.mates;
        if (m == null) return 0;
        var c = 0;
        for (final o in mates) {
          c += m[o] ?? 0;
        }
        return c * _f.mateW;
      }

      final keyed =
          bc
              .map(
                (p) => (
                  p: p,
                  key:
                      _slotCost(
                        p.id,
                        slot.pos,
                        sc,
                        p.pos.length,
                        _borrowedOf(p, slot),
                      ) +
                      mateKey(p.id) +
                      _rnd.nextDouble() * 1.6 -
                      // 꼭 서야 하는 사람부터 — 가지치기가 늦게 걸리지 않게.
                      (rule != null && rule.must.contains(p.id) ? 100 : 0),
                ),
              )
              .toList()
            ..sort((x, y) => x.key.compareTo(y.key));

      final tm = slot.team;
      for (final e in keyed) {
        final p = e.p;
        final isNM = _countsNM(p, slot.pos);
        used.add(p.id);
        assign[bi] = _Assign(
          p.id,
          p.name,
          slot.pos,
          tm,
          slot.def,
          borrowed: _borrowedOf(p, slot),
        );
        left[tm]--;
        if (must != null && must[tm].contains(p.id)) need[tm]--;
        if (isNM) nm[tm]++;
        onAssign(p, tm, 1);
        if (bt(depth + 1)) return true;
        onAssign(p, tm, -1);
        left[tm]++;
        if (must != null && must[tm].contains(p.id)) need[tm]++;
        if (isNM) nm[tm]--;
        used.remove(p.id);
        assign[bi] = null;
      }
      return false;
    }

    return bt(0) ? assign : null;
  }

  // ── 코어 분할(ABC) ────────────────────────────────────────────────────────

  /// 이 인원이 템플릿을 채울 수 있는지(단순 이분매칭). 티어는 보지 않는다.
  bool _fitsTemplate(List<AnchigiPlayer> members, AnchigiTemplate tpl) {
    final ms = members.toList()
      ..sort((a, b) => a.pos.length.compareTo(b.pos.length));
    final slots = tpl.slots;
    final used = List<bool>.filled(slots.length, false);

    bool bt(int i) {
      if (i == ms.length) return true;
      for (var k = 0; k < slots.length; k++) {
        if (used[k] || !ms[i].pos.contains(slots[k].role)) continue;
        used[k] = true;
        if (bt(i + 1)) return true;
        used[k] = false;
      }
      return false;
    }

    return bt(0);
  }

  bool _coreFits(List<AnchigiPlayer> core, int t) {
    for (final o in _tplsOfSize(t)) {
      if (_fitsTemplate(core, o)) return true;
    }
    return false;
  }

  /// A·B는 정확히 T명, C는 나머지. 참석이 2T~3T가 아니면 불가.
  List<int>? _coreSizes(int n, int t) {
    if (n < 2 * t || n > 3 * t) return null;
    return [t, t, n - 2 * t];
  }

  int? _pinTeamOf(AnchigiPlayer p) => _pinsOn ? p.pinTeam : null;

  List<List<AnchigiPlayer>>? _makeCores(
    List<AnchigiPlayer> pool,
    List<int> szs,
    int t, {
    bool restC = true,
  }) {
    final sc0 = _snapshot(pool);

    bool overusedSetter(AnchigiPlayer p) {
      final ps = p.pos;
      return ps.length == 1 &&
          ps[0] == _setterKey &&
          sc0.byId[p.id]!.load >= sc0.avgPlay + kSetterOveruseN;
    }

    // 유연성이 낮은 사람부터 배정해야 자리가 막히지 않는다.
    // 과다 출전 세터 전용은 뒤로 밀어 작은 C 코어로 가게 한다.
    final byFlex =
        pool
            .map(
              (p) => (
                p: p,
                over: overusedSetter(p) ? 1 : 0,
                flex: p.pos.length,
                jit: _rnd.nextDouble(),
              ),
            )
            .toList()
          ..sort((a, b) {
            // 팀을 지정(📌)해 둔 사람부터 — 뒤로 밀리면 자리가 없어 실패한다.
            final ap = _pinTeamOf(a.p) == null ? 1 : 0;
            final bp = _pinTeamOf(b.p) == null ? 1 : 0;
            if (ap != bp) return ap - bp;
            if (a.over != b.over) return a.over - b.over;
            if (a.flex != b.flex) return a.flex - b.flex;
            return a.jit.compareTo(b.jit);
          });

    final cores = <List<AnchigiPlayer>>[[], [], []];
    final coreOf = <String, int>{};

    // 코어에 넣을 때 이미 들어간 사람과 같이 뛴 횟수 — 적은 코어를 고른다.
    double mateWith(AnchigiPlayer p, List<AnchigiPlayer> core) {
      final m = _st(p.id).mates;
      var c = 0;
      for (final q in core) {
        c += m[q.id] ?? 0;
      }
      return c * _f.mateW;
    }

    for (final e in byFlex) {
      final p = e.p;
      final want = _pinTeamOf(p);
      final order =
          [0, 1, 2]
              .where(
                (c) =>
                    (want == null || c == want) &&
                    cores[c].length < szs[c] &&
                    _coreFits([...cores[c], p], t),
              )
              .map(
                (c) => (
                  c: c,
                  // 남은 자리가 많을수록, 같이 뛴 사람이 적을수록 먼저.
                  key:
                      mateWith(p, cores[c]) -
                      (szs[c] - cores[c].length) * 0.75 +
                      _rnd.nextDouble() * 2.0 +
                      // 성별을 정해 둔 사람은 세 코어에 고르게.
                      (p.gender == null
                          ? 0
                          : cores[c].where((q) => q.gender == p.gender).length *
                                10),
                ),
              )
              .toList()
            ..sort((a, b) => a.key.compareTo(b.key));
      if (order.isEmpty) return null;
      // ☕ 첫 경기 쉬기는 C 코어로 — 첫 경기(A vs B) 동안 C 는 쉰다.
      // (restC 가 꺼져 있으면 보내지 않는다 — _solveRoundABC 참고)
      final c = restC && p.restFirst && order.any((o) => o.c == 2)
          ? 2
          : order.first.c;
      cores[c].add(p);
      coreOf[p.id] = c;
    }

    _coreOf = coreOf;
    return cores;
  }

  // ── 경기 풀이 ─────────────────────────────────────────────────────────────

  GameResult? _solveGameABC(
    List<AnchigiPlayer> pool,
    _Sc sc,
    int t,
    int gi,
    int tries,
    int bud,
    bool allowEmpty,
  ) {
    final pr = kPairs[gi % 3];
    final x = pr[0], y = pr[1], z = pr[2];
    final must = [<String>{}, <String>{}];
    for (final p in pool) {
      // ☕ 이번 경기 쉬기를 바라는 사람은 자기 코어 경기라도 꼭 뛰게 하지 않는다.
      if (sc.byId[p.id]?.restNow == true) continue;
      // 다 해보기: 코어 전원 출전을 강제하지 않는다. 쉬는 코어 사람은 _tryAllGate 를
      // 통과할 때만 들어오고 kTryBorrowCost 가 붙는다. 상대 코어 사람이 넘어오지 못하게
      // 막는 건 slot.allow 가 그대로 한다. (웹과 같음)
      if (tryAll) continue;
      final c = _coreOf[p.id];
      if (c == x) {
        must[0].add(p.id);
      } else if (c == y) {
        must[1].add(p.id);
      }
    }
    final names = [kTeamName[x], kTeamName[y]];
    final opts = _tplsOfSize(t);
    // 각 팀은 자기 코어 + 쉬는 코어(Z)에서만 차출한다.
    final allowA = [x, z], allowB = [y, z];

    int allowOf(List<_Slot> sl) => allowEmpty ? _emptyAllowance(pool, sl) : 0;
    final gate = tryAll ? _tryAllGate(pool, sc, opts) : null;

    GameResult? probe;
    for (var i = 0; i < opts.length && probe == null; i++) {
      for (var j = 0; j < opts.length && probe == null; j++) {
        final sl = _mkSlots(opts[i], opts[j], allowA, allowB);
        final as = _search(pool, sc, sl, must, 6000, bud, allowOf(sl), gate);
        if (as != null) {
          probe = _finish(pool, sc, as, names, [opts[i].id, opts[j].id]);
        }
      }
    }
    if (probe == null) return null;

    var best = probe;
    // 원본의 `tries || 40`: 0이 넘어오면 40회가 된다(그대로 유지).
    final n = tries == 0 ? 40 : tries;
    for (var i = 0; i < n; i++) {
      final a = opts[_rnd.nextInt(opts.length)];
      final b = opts[_rnd.nextInt(opts.length)];
      final sl = _mkSlots(a, b, allowA, allowB);
      final as = _search(pool, sc, sl, must, 3000, bud, allowOf(sl), gate);
      if (as == null) continue;
      final r = _finish(pool, sc, as, names, [a.id, b.id]);
      if (r.cost < best.cost) best = r;
    }
    return best;
  }

  /// 다 해보기의 A · B · C 에서 쉬는 코어 사람을 데려와도 되는 경우. (웹 tryAllGate 와 같음)
  ///  - 그 팀 코어만으로 자리가 다 안 차면 원래대로 누구든(평소 A · B · C 와 같다).
  ///  - 아니면 그 사람이 아직 안 서 본 신청 자리이고, 자기 코어 경기에서는 그 자리를
  ///    얻을 수 없을 때만 — 자기 코어에 그 자리만 하는 사람이 그 자리 수만큼 있을 때.
  /// 그래야 집에서도 해 볼 수 있는 자리 때문에 남의 경기 자리를 뺏지 않고,
  /// 데려온 사람의 빈자리를 메우려 또 데려오는 사슬도 생기지 않는다.
  bool Function(AnchigiPlayer, _Slot, int) _tryAllGate(
    List<AnchigiPlayer> pool,
    _Sc sc,
    List<AnchigiTemplate> opts,
  ) {
    final coreN = [0, 0, 0];
    for (final p in pool) {
      final c = _coreOf[p.id];
      if (c != null) coreN[c]++;
    }
    final maxOf = <String, int>{};
    for (final t in opts) {
      final c = <String, int>{};
      for (final d in t.slots) {
        c[d.role] = (c[d.role] ?? 0) + 1;
      }
      c.forEach((k, v) {
        if ((maxOf[k] ?? 0) < v) maxOf[k] = v;
      });
    }
    bool blockedAtHome(AnchigiPlayer p, String pos) {
      final home = _coreOf[p.id];
      final only = pool
          .where(
            (q) =>
                q.id != p.id &&
                _coreOf[q.id] == home &&
                q.pos.length == 1 &&
                q.pos[0] == pos,
          )
          .length;
      return only >= (maxOf[pos] ?? 0);
    }

    return (p, sl, teamSize) {
      final al = sl.allow;
      if (al == null || _coreOf[p.id] == al[0]) return true;
      if (coreN[al[0]] < teamSize) return true;
      final s = sc.byId[p.id];
      return s != null && _untried(s, sl.pos) && blockedAtHome(p, sl.pos);
    };
  }

  /// 성별 규칙을 걸고 푼다. 안 되면 양 팀 같은 수 → 성별 순으로 푼다.
  GameResult? _solveGameRules(List<AnchigiPlayer> pool, _Sc sc, int gi) {
    final k = gi < gameKinds.length ? gameKinds[gi] : '';
    final kind = k == 'm' || k == 'f' ? k : '';
    if (kind.isEmpty) return _solveGameFree(pool, sc, 0);

    final (_, bigA) = _teamSpan(0);
    final (_, bigB) = _teamSpan(1);
    final seats = bigA + bigB;
    final first = pool.where((p) => p.gender == kind).toList();
    final on = min(first.length, seats);
    // 양 팀 같은 수(홀수면 1명 차이). 한 팀이 작아 다 못 받으면 나머지는 큰 팀으로.
    final int cap = max((on + 1) ~/ 2, on - min(bigA, bigB));
    final pinned = [
      for (final tm in const [0, 1])
        first.where((p) => _pinTeamOf(p) == tm).length,
    ];

    final steps = [
      // 팀을 고정한 사람이 많으면 같은 수로는 못 나눈다(9명을 한 팀에 묶어 둔 날 등).
      // 진행하는 사람이 지정한 팀이 먼저라 수 맞추기만 조용히 푼다.
      if (pinned.reduce(max) <= cap) (gender: true, even: true, relaxed: ''),
      if (pinned.any((n) => n > 0)) (gender: true, even: false, relaxed: ''),
      (gender: false, even: false, relaxed: 'gender'),
    ];
    for (final st in steps) {
      // 먼저 채울 성별이 자리보다 많으면 다른 성별은 이 경기에 서지 않는다.
      final only = st.gender && first.length > seats;
      _rule = st.gender
          ? _Rule(
              kind: kind,
              cap: st.even ? cap : null,
              must: only ? const {} : {for (final p in first) p.id},
            )
          : null;
      final GameResult? g;
      try {
        g = _solveGameFree(only ? first : pool, sc, 0);
      } finally {
        _rule = null;
      }
      if (g == null) continue;
      final on = {
        for (final team in g.teams)
          for (final a in team)
            if (!a.empty) a.id,
      };
      return g.copyWith(
        kind: kind,
        relaxed: st.relaxed,
        // 코트에 못 선 다른 성별도 대기로.
        bench: [
          for (final p in pool)
            if (!on.contains(p.id)) PlayerRef(id: p.id, name: p.name),
        ],
      );
    }
    return null;
  }

  GameResult? _solveGameFree(List<AnchigiPlayer> pool, _Sc sc, int tries) {
    final optsA = _tplsFor(0), optsB = _tplsFor(1);
    // 이 두 구성을 붙이면 비는 자리 수. 채울 수 없는 조합은 탐색하지 않는다 —
    // 끝까지 뒤져야 안 된다는 걸 알게 되어 여기서 시간을 다 쓴다.
    final gapOf = [
      for (final a in optsA)
        [for (final b in optsB) _emptyAllowance(pool, _mkSlots(a, b))],
    ];
    GameResult? probe;
    var bud = _budStart;
    var allow = 0;
    // 1차는 자리를 다 채우는 배치만 본다. 그래도 안 되면(인원 부족 등)
    // 2차에서 모자란 자리를 비워 둔 배치를 허용한다.
    for (var pass = 0; pass < 2 && probe == null; pass++) {
      for (bud = _budStart; bud <= kMaxBudget && probe == null; bud++) {
        for (var i = 0; i < optsA.length && probe == null; i++) {
          for (var j = 0; j < optsB.length && probe == null; j++) {
            if (pass == 0 && gapOf[i][j] > 0) continue;
            final sl = _mkSlots(optsA[i], optsB[j]);
            allow = gapOf[i][j];
            final as = _search(pool, sc, sl, null, 20000, bud, allow);
            if (as != null) {
              probe = _finish(
                pool,
                sc,
                as,
                ['A', 'B'],
                [optsA[i].id, optsB[j].id],
              );
              usedBudget = bud;
            }
          }
        }
      }
    }
    if (probe == null) return null;

    bud = usedBudget;
    var best = probe;
    final n = tries == 0 ? 60 : tries;
    for (var i = 0; i < n; i++) {
      final ai = _rnd.nextInt(optsA.length), bi = _rnd.nextInt(optsB.length);
      if (allow == 0 && gapOf[ai][bi] > 0) continue;
      final a = optsA[ai], b = optsB[bi];
      final sl = _mkSlots(a, b);
      final as = _search(pool, sc, sl, null, 3000, bud, gapOf[ai][bi]);
      if (as == null) continue;
      final r = _finish(pool, sc, as, ['A', 'B'], [a.id, b.id]);
      if (r.cost < best.cost) best = r;
    }
    return best;
  }

  /// 한 경기를 마친 뒤 라운드 안의 누적치를 갱신한다.
  /// 연속 대기(bstreak)는 앞 라운드에서 이어받아 여기서 오르내린다 — 뛰면 0으로 돌아간다.
  void _applyGame(_Sc sc, GameResult g) {
    for (final team in g.teams) {
      final ids = [
        for (final a in team)
          if (!a.empty) a.id,
      ];
      for (final x in ids) {
        final m = sc.byId[x]!.mates;
        for (final y in ids) {
          if (x != y) m[y] = (m[y] ?? 0) + 1;
        }
      }
      for (final a in team) {
        if (a.empty) continue;
        final snap = sc.byId[a.id]!;
        snap.play++;
        snap.pos[a.pos] = (snap.pos[a.pos] ?? 0) + 1;
        snap.bstreak = 0;
      }
    }
    for (final b in g.bench) {
      final snap = sc.byId[b.id]!;
      snap.bench++;
      snap.bstreak++;
    }
    for (final x in g.left) {
      sc.byId[x.id]?.missed++;
    }
    _refreshAvg(sc);
  }

  // ── 라운드 풀이 ───────────────────────────────────────────────────────────

  List<GameResult>? _runRoundABC(
    List<AnchigiPlayer> pool,
    int t,
    bool quality,
    int bud,
    bool allowEmpty, {
    bool restC = true,
  }) {
    final szs = _coreSizes(pool.length, t);
    if (szs == null) return null;
    final cores = _makeCores(pool, szs, t, restC: restC);
    if (cores == null) return null;
    for (final c in cores) {
      if (!_coreFits(c, t)) return null;
    }

    final sc = _snapshot(pool);
    final games = <GameResult>[];
    final coreRefs = [
      for (var c = 0; c < 3; c++)
        pool
            .where((p) => _coreOf[p.id] == c)
            .map((p) => PlayerRef(id: p.id, name: p.name))
            .toList(),
    ];

    for (var i = 0; i < nGames; i++) {
      final avail = _availForGame(pool, round, i);
      _markRest(sc, i);
      final g = _solveGameABC(
        avail,
        sc,
        t,
        i,
        quality ? 20 : 0,
        bud,
        allowEmpty,
      );
      if (g == null) return null;

      games.add(g.copyWith(left: _absent(pool, avail, i), cores: coreRefs));

      _applyGame(sc, games.last);
    }
    return games;
  }

  RoundResult? _solveRoundABC() {
    // 이 라운드에 한 경기도 없는 사람(아직 안 옴 · 이미 감)은 코어 인원으로 세지 않는다.
    final pool = [
      for (final p in present)
        if ([
          for (var i = 0; i < nGames; i++) i,
        ].any((i) => _availForGame([p], round, i).isNotEmpty))
          p,
    ];
    final szList = _sizes()
        .where((t) => _coreSizes(pool.length, t) != null)
        .toList();
    if (szList.isEmpty) return null;

    List<GameResult>? found;
    var bestT = 0, bestBud = 0, bestPass = 0;
    var bestRestC = true;
    // 예산 완화는 최후의 수단 — 각 예산에서 코어를 여러 번 다시 짜본 뒤에야 올린다.
    // ☕ 가 있으면 뒤 절반만 통할 수 있어 더 해 본다(40번으로는 수백 번에 한 번꼴로 놓쳤다).
    final tries = pool.any((p) => p.restFirst) ? 120 : 80;
    for (var pass = 0; pass < 2 && found == null; pass++) {
      for (var bud = _budStart; bud <= kMaxBudget && found == null; bud++) {
        for (var i = 0; i < tries && found == null; i++) {
          final t = szList[_rnd.nextInt(szList.length)];
          // ☕ 를 C 코어로 보내면 코어가 안 나오는 명단도 있다(그 사람이 OP 가능자
          // 둘 중 하나 등). 앞 절반은 C 로 보내 보고, 뒤 절반은 보내지 않는다 —
          // ☕ 때문에 A·B·C 를 포기하고 자유 편성으로 내려가면 안 된다.
          // 그때도 첫 경기 대기 쪽으로는 비용(kRestFirstCost)이 민다. (웹과 같음)
          final restC = i < 40;
          final r = _runRoundABC(pool, t, false, bud, pass == 1, restC: restC);
          if (r != null) {
            found = r;
            bestT = t;
            bestBud = bud;
            bestPass = pass;
            bestRestC = restC;
            usedBudget = bud;
          }
        }
      }
    }
    if (found == null) return null;

    var best = found;
    var bestCost = _totalCost(found);
    for (var k = 0; k < 6; k++) {
      final r = _runRoundABC(
        pool,
        bestT,
        true,
        bestBud,
        bestPass == 1,
        restC: bestRestC,
      );
      if (r != null && _totalCost(r) < bestCost) {
        best = r;
        bestCost = _totalCost(r);
      }
    }
    return RoundResult(
      round: round,
      games: best,
      mode: mode,
      prio: prio,
      sport: sport,
      tactic: tactic,
      budget: usedBudget,
      flexAsked: _budStart,
      teamSize: bestT,
    );
  }

  RoundResult? _solveRoundFree() {
    final sc = _snapshot(present);
    final games = <GameResult>[];
    var maxBud = _budStart;

    for (var i = 0; i < nGames; i++) {
      final avail = _availForGame(present, round, i);
      _markRest(sc, i);
      final g = _solveGameRules(avail, sc, i);
      if (g == null) return null;
      if (usedBudget > maxBud) maxBud = usedBudget;

      games.add(g.copyWith(left: _absent(present, avail, i)));

      _applyGame(sc, games.last);
    }

    usedBudget = maxBud;
    return RoundResult(
      round: round,
      games: games,
      mode: mode,
      prio: prio,
      sport: sport,
      tactic: tactic,
      budget: maxBud,
      flexAsked: _budStart,
    );
  }

  double _totalCost(List<GameResult> gs) => gs.fold(0.0, (s, g) => s + g.cost);

  RoundResult? solveRound() {
    if (present.isEmpty) return null;
    pinsRelaxed = false;
    abcFellBack = false;
    final anyPin = present.any((p) => p.pinned != null || p.pinTeam != null);

    // 1) 고른 모드 그대로, 고정을 지켜서.
    var r = _attempt();

    // 2) 고정(📌)을 다 지키면 답이 없을 수 있다 — 풀고 같은 모드로 한 번 더.
    //    (A · B · C 를 포기하기 전에 이걸 먼저 본다. 고정 때문에 막힌 건데
    //     자유 편성으로 내려가면 엉뚱한 안내가 나간다.)
    if (r == null && anyPin) {
      _pinsOn = false;
      r = _attempt();
      _pinsOn = true;
      if (r != null) pinsRelaxed = true;
    }

    // 3) 그래도 안 되면 자유 편성으로. A · B · C 는 팀 인원의 2~3배가 필요하다.
    if (r == null && mode == 'abc') {
      r = _solveRoundFree();
      if (r == null && anyPin) {
        _pinsOn = false;
        r = _solveRoundFree();
        _pinsOn = true;
        if (r != null) pinsRelaxed = true;
      }
      if (r != null) abcFellBack = true;
    }
    if (r == null) return null;

    return r.copyWith(
      pinsRelaxed: pinsRelaxed,
      abcFellBack: abcFellBack,
      mode: abcFellBack ? 'free' : mode,
    );
  }

  RoundResult? _attempt() =>
      mode == 'abc' ? _solveRoundABC() : _solveRoundFree();

  /// 자리가 빌 것 같은 상황인지 — 막는 판단이 아니라 미리 알려주는 판단이다.
  bool shortHanded() {
    if (present.isEmpty) return false;
    // 한 조합이라도 자리를 다 채울 수 있으면 부족하지 않다.
    for (final a in _tplsFor(0)) {
      for (final b in _tplsFor(1)) {
        if (_emptyAllowance(present, _mkSlots(a, b)) == 0) return false;
      }
    }
    return true;
  }

  // ── 사전 진단 ─────────────────────────────────────────────────────────────

  /// 이 자리가 한 경기에 두 팀 합쳐 가장 적게 · 많게 몇 개인지.
  (int, int) _slotSpan(String p) {
    var lo = 0, hi = 0;
    for (final team in const [0, 1]) {
      final c = _tplsFor(
        team,
      ).map((t) => t.slots.where((s) => s.role == p).length);
      lo += c.reduce(min);
      hi += c.reduce(max);
    }
    return (lo, hi);
  }

  /// 한 경기에 서는 가장 적은 · 많은 인원(두 팀 합).
  (int, int) get courtSpan {
    final a = _teamSpan(0), b = _teamSpan(1);
    return (a.$1 + b.$1, a.$2 + b.$2);
  }

  /// 인원·자리가 모자란 이유를 모두. 넉넉하면 빈 목록.
  /// 이제 뽑기를 막지 않고 '이런 자리가 빈다'는 안내로만 쓴다.
  List<InfeasibleReason> diagnose() {
    final out = <InfeasibleReason>[];
    final n = present.length;
    final mc = courtSpan.$1;

    if (n < mc) {
      return [
        InfeasibleReason('short', {'mc': '$mc', 'n': '$n'}),
      ];
    }
    final bench = n - mc;

    for (final p in _seats) {
      final onlyList = present
          .where((q) => q.pos.length == 1 && q.pos[0] == p)
          .toList();
      final maxs = _slotSpan(p).$2;
      if (onlyList.length > maxs + bench) {
        out.add(
          InfeasibleReason('only', {
            'pos': p,
            'cnt': '${onlyList.length}',
            'names': onlyList.map((q) => q.name).join(', '),
            'max': '$maxs',
            'bench': '$bench',
          }),
        );
      }
    }

    for (final p in _seats) {
      final mins = _slotSpan(p).$1;
      if (mins == 0) continue;
      final able = present.where((q) => q.pos.contains(p)).length;
      if (able < mins) {
        out.add(
          InfeasibleReason('few', {'pos': p, 'able': '$able', 'min': '$mins'}),
        );
      }
    }

    if (mode == 'abc') {
      final ok = _sizes().where((t) => _coreSizes(n, t) != null).toList();
      if (ok.isEmpty) {
        out.add(
          InfeasibleReason('abc', {
            'ranges': _sizes().map((t) => '${2 * t}~${3 * t}').join(', '),
            'n': '$n',
          }),
        );
      }
    }

    return out;
  }
}
