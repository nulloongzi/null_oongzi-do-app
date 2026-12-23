// anchigi_day_planner.dart — 하루치 한꺼번에 뽑기. 웹 anchigi.html dayBoard · dayPlanner 와 같은 식.
// 순수 Dart(Flutter import 금지) — compute()로 Isolate에서 돌리기 위함.
//
// 라운드를 하나씩 뽑으면 뒤 라운드에서 앞 라운드의 치우침을 되돌릴 수 없다.
// 그래서 남은 라운드를 끝까지 뽑아 본 뒤, 하루 전체를 놓고 점수를 매기며 같은 경기
// 안에서 사람을 맞바꿔 고르게 만든다. 이것을 몇 벌 해서 가장 고른 것을 고른다.
//  · 바꾸는 건 사람뿐이다 — 포메이션 · 자리 · 팀 이름은 뽑힌 그대로 둔다.
//  · A · B · C 는 코어가 섞이면 안 되므로 맞바꾸지 않고, 여러 벌 중에서 고르기만 한다.
import 'dart:math';

import '../../models/anchigi/anchigi_constants.dart';
import '../../models/anchigi/anchigi_player.dart';
import '../../models/anchigi/anchigi_round.dart';
import 'anchigi_solver.dart';

/// 두 경기 내리 쉬기 — 이어질수록 한 번씩 더.
const double _restTwice = 300;

/// 있었던 시간만큼의 몫보다 더 · 덜 뛴 경기 수의 제곱.
const double _even = 60;

/// 같은 팀이 된 횟수의 제곱, 그리고 네 번째부터 더.
const double _mate = 1.2;
const double _mateMany = 15;

/// 사람이 없어 빈자리.
const double _empty = 200;

/// 처음에 나빠지는 교환을 봐주는 정도와, 끝날 때 그 비율.
const double _heat = 80;
const double _cool = 0.01;

const int _tries = 3;
const int _triesAbc = 12;
const int _swaps = 120000;
const Duration _limit = Duration(seconds: 7);

/// compute() 진입점. 이번 라운드부터 끝나는 시각까지의 배치. 한 라운드도 안 나오면 null.
List<RoundResult>? planDayIsolate(SolveRequest req) {
  final mr = req.schedule.maxRounds(req.nGames);
  // 끝나는 시각을 모르면(99) 이번 라운드만.
  final n = mr >= 99 ? 1 : max(1, mr - req.round + 1);
  final watch = Stopwatch()..start();
  List<RoundResult>? best;
  var bestCost = double.infinity;
  for (var k = 0; k < (req.mode == 'abc' ? _triesAbc : _tries); k++) {
    if (k > 0 && watch.elapsed > _limit) break;
    final rounds = _drawAll(req, n);
    if (rounds.isEmpty) return best;
    final board = _DayBoard(req, rounds);
    final cost = board.improve();
    if (cost < bestCost) {
      bestCost = cost;
      best = board.result();
    }
  }
  return best;
}

/// 남은 라운드를 차례로 뽑는다. 뽑은 라운드는 확정한 것으로 치고 다음을 뽑는다.
List<RoundResult> _drawAll(SolveRequest req, int n) {
  final out = <RoundResult>[];
  var cur = req.copyWith(
    stat: {for (final e in req.stat.entries) e.key: e.value.copy()},
  );
  for (var i = 0; i < n; i++) {
    final r = AnchigiSolver(cur).solveRound();
    if (r == null) break;
    out.add(r);
    tallyGames(r.games, cur.stat);
    final streak = Map<String, int>.from(cur.benchStreak);
    final missed = Map<String, int>.from(cur.missed);
    for (final g in r.games) {
      final benched = {for (final b in g.bench) b.id};
      final on = {
        for (final t in g.teams)
          for (final a in t)
            if (!a.empty) a.id,
      };
      for (final p in cur.present) {
        streak[p.id] = benched.contains(p.id) ? (streak[p.id] ?? 0) + 1 : 0;
        if (!benched.contains(p.id) && !on.contains(p.id)) {
          missed[p.id] = (missed[p.id] ?? 0) + 1;
        }
      }
    }
    cur = cur.copyWith(
      round: cur.round + 1,
      benchStreak: streak,
      missed: missed,
    );
  }
  return out;
}

/// 확정한 경기들을 기록에 더한다.
void tallyGames(List<GameResult> games, Map<String, AnchigiStat> stat) {
  AnchigiStat of(String id) => stat[id] ??= AnchigiStat();
  for (final g in games) {
    for (final team in g.teams) {
      final ids = [
        for (final a in team)
          if (!a.empty) a.id,
      ];
      for (final a in team) {
        if (a.empty) continue;
        final s = of(a.id);
        s.play++;
        s.pos[a.pos] = (s.pos[a.pos] ?? 0) + 1;
        // 같은 팀으로 뛴 횟수 — 다음 라운드에 새 짝을 만들 때 쓴다.
        for (final o in ids) {
          if (o != a.id) s.mates[o] = (s.mates[o] ?? 0) + 1;
        }
      }
    }
    for (final b in g.bench) {
      of(b.id).bench++;
    }
  }
}

enum _On { away, bench, court }

/// 한 사람의 하루.
class _Man {
  final AnchigiPlayer p;

  /// 지금까지 이어서 쉰 경기 · 뛴 경기 · 있었던 경기.
  final int streak, play0, was0;

  /// 자리 번호별: 적합도 · 지금까지 선 횟수 · 실험 자리인지 · 설 수 있는지.
  final List<int> fit, pos0;
  final List<bool> offMain, can;
  final List<_On> on;

  /// 경기마다 선 자리 번호. 안 뛰면 -1.
  final List<int> at;

  /// 하루 몫(경기 수).
  double share = 0;

  _Man(
    this.p,
    this.streak,
    this.play0,
    this.was0,
    this.fit,
    this.pos0,
    this.offMain,
    this.can,
    int games,
  ) : on = List.filled(games, _On.away),
      at = List.filled(games, -1);
}

class _Seat {
  final int team, index, pos;
  int who;
  _Seat(this.team, this.index, this.pos, this.who);
}

class _Game {
  final GameResult g;
  final bool first, pins;
  final List<_Seat> seats = [];
  final List<int> bench = [];

  /// 팀별 자리 번호(seats 의 색인).
  final List<List<int>> teams = [[], []];

  /// 팀별 실험 자리 한도.
  final List<int> limit = [0, 0];

  _Game(this.g, {required this.first, required this.pins});

  bool get swappable => g.cores == null && seats.length >= 2;
}

/// 라운드들을 하루로 놓고 점수를 매기고 고치는 판. 확정한 기록에 이어서 센다.
class _DayBoard {
  final SolveRequest req;
  final List<RoundResult> rounds;
  final PrioWeights _f;
  final List<String> _pos;
  final Random _rnd = Random();
  final List<_Man> _men = [];
  final List<_Game> _games = [];

  /// 같은 팀이 된 횟수.
  late final List<List<int>> _pairs;
  late final List<int> _cnt = List.filled(_pos.length, 0);

  _DayBoard(this.req, this.rounds)
    : _f = prioOf(req.prio),
      _pos = posOfSport(req.sport) {
    final total = rounds.fold(0, (n, r) => n + r.games.length);
    final idx = <String, int>{};
    for (final p in req.present) {
      final s = req.stat[p.id] ?? AnchigiStat();
      idx[p.id] = _men.length;
      _men.add(
        _Man(
          p,
          req.benchStreak[p.id] ?? 0,
          s.play,
          s.play + s.bench,
          [for (final q in _pos) p.fitOf(q)],
          [for (final q in _pos) s.pos[q] ?? 0],
          [for (final q in _pos) _offMain(p, q)],
          [for (final q in _pos) p.pos.contains(q)],
          total,
        ),
      );
    }
    _pairs = [
      for (final a in req.present)
        [for (final b in req.present) req.stat[a.id]?.mates[b.id] ?? 0],
    ];

    var k = 0;
    for (final r in rounds) {
      for (var gi = 0; gi < r.games.length; gi++, k++) {
        final g = r.games[gi];
        final box = _Game(g, first: gi == 0, pins: !r.pinsRelaxed);
        for (var t = 0; t < 2; t++) {
          for (var x = 0; x < g.teams[t].length; x++) {
            final a = g.teams[t][x], w = idx[a.id];
            if (a.empty || w == null) continue;
            final q = _pos.indexOf(a.pos);
            for (final o in box.teams[t]) {
              final v = box.seats[o].who;
              _pairs[w][v]++;
              _pairs[v][w]++;
            }
            box.teams[t].add(box.seats.length);
            box.seats.add(_Seat(t, x, q, w));
            _men[w].on[k] = _On.court;
            _men[w].at[k] = q;
            if (_men[w].offMain[q]) box.limit[t]++;
          }
          // 실험 자리는 뽑을 때 쓴 만큼까지만.
          box.limit[t] = max(box.limit[t], r.budget);
        }
        for (final b in g.bench) {
          final w = idx[b.id];
          if (w == null) continue;
          box.bench.add(w);
          _men[w].on[k] = _On.bench;
        }
        _games.add(box);
      }
    }
    _setShares();
  }

  /// 주 자리가 아니면 실험 자리. 다 해보기에서는 도전 자리만(솔버와 같음).
  bool _offMain(AnchigiPlayer p, String q) {
    final t = p.tierOf(q);
    return req.tryAll ? (t != 'main' && t != 'sub') : t != 'main';
  }

  /// 각자의 몫 — 있었던 경기 × 평균 출전 비율. 먼저 가는 사람은 남은 경기를 못 뛰니
  /// 하루 몫을 있는 동안 채운다(한 라운드씩 뽑을 때도 먼저 넣는다).
  void _setShares() {
    var played = 0, seen = 0;
    for (final m in _men) {
      played += m.play0 + m.on.where((x) => x == _On.court).length;
      seen += m.was0 + m.on.where((x) => x != _On.away).length;
    }
    final rate = seen == 0 ? 0.0 : played / seen;
    for (final m in _men) {
      final here = m.on.where((x) => x != _On.away).length;
      final last = m.on.lastIndexWhere((x) => x != _On.away);
      final leaves = m.p.leave != null && m.p.leave!.isNotEmpty;
      final tail = leaves && here > 0 ? _games.length - 1 - last : 0;
      m.share = min((m.play0 + here).toDouble(), rate * (m.was0 + here + tail));
    }
  }

  double _manCost(int w) {
    final m = _men[w];
    var c = 0.0;
    var run = m.streak, n = m.play0;
    _cnt.fillRange(0, _cnt.length, 0);
    for (var k = 0; k < _games.length; k++) {
      if (m.on[k] == _On.bench) {
        if (++run > 1) c += _restTwice * (run - 1);
      } else {
        run = 0;
      }
      if (m.on[k] != _On.court) continue;
      n++;
      _cnt[m.at[k]]++;
      c += (2 - m.fit[m.at[k]]) * _f.fitW * 1.5;
      if (_games[k].first && m.p.restFirst) c += kRestFirstCost * 2;
    }
    c += (n - m.share) * (n - m.share) * _even;
    final many = m.can.where((x) => x).length > 1;
    for (var q = 0; q < _cnt.length; q++) {
      if (many && _cnt[q] > 0) {
        final x = m.pos0[q] + _cnt[q];
        c += x * x * _f.varietyW * 0.3;
      }
      // 신청 포지션 다 해보기 — 하루가 끝날 때까지 안 서 본 자리.
      if (req.tryAll && m.fit[q] >= 1 && m.pos0[q] == 0 && _cnt[q] == 0) {
        c += kTryAllBonus;
      }
    }
    return c;
  }

  double _pairCost(int n) =>
      n * n * _mate * (_f.mateW / 0.6) +
      (n > 3 ? (n - 3) * (n - 3) * _mateMany : 0);

  /// 한 경기의 두 팀 — 자리 적합도와 성별이 한쪽에 몰리지 않게.
  double _gameCost(_Game g) {
    double side(int t) {
      if (g.teams[t].isEmpty) return 0;
      var fit = 0;
      for (final x in g.teams[t]) {
        fit += _men[g.seats[x].who].fit[g.seats[x].pos];
      }
      return fit / g.teams[t].length;
    }

    var sex = 0;
    for (final s in g.seats) {
      final v = switch (_men[s.who].p.gender) {
        'f' => 1,
        'm' => -1,
        _ => 0,
      };
      sex += s.team == 0 ? v : -v;
    }
    return (side(0) - side(1)).abs() * _f.balanceW * 3 + sex.abs() * 4;
  }

  double _total() {
    var c = 0.0;
    for (var w = 0; w < _men.length; w++) {
      c += _manCost(w);
      for (var v = w + 1; v < _men.length; v++) {
        c += _pairCost(_pairs[w][v]);
      }
    }
    for (final g in _games) {
      c += _gameCost(g);
      for (final t in g.g.teams) {
        c += t.where((a) => a.empty).length * _empty;
      }
    }
    return c;
  }

  /// 자리에서 일어난다. 달라진 짝 비용을 돌려준다.
  double _stand(_Game g, int seat) {
    final w = g.seats[seat].who;
    g.seats[seat].who = -1;
    return _shift(g, seat, w, -1);
  }

  double _sit(_Game g, int seat, int w) {
    final c = _shift(g, seat, w, 1);
    g.seats[seat].who = w;
    return c;
  }

  double _shift(_Game g, int seat, int w, int d) {
    var c = 0.0;
    for (final x in g.teams[g.seats[seat].team]) {
      final v = g.seats[x].who;
      if (v < 0 || x == seat) continue;
      final n = _pairs[w][v];
      c += _pairCost(n + d) - _pairCost(n);
      _pairs[w][v] = n + d;
      _pairs[v][w] = n + d;
    }
    return c;
  }

  bool _canSit(_Game g, int w, _Seat s) {
    final m = _men[w];
    if (!m.can[s.pos]) return false;
    if (!g.pins) return true;
    final pin = m.p.pinned, team = m.p.pinTeam;
    return (pin == null || pin == _pos[s.pos]) &&
        (team == null || team == 2 || team == s.team);
  }

  bool _offOk(_Game g) {
    var a = 0, b = 0;
    for (final s in g.seats) {
      if (!_men[s.who].offMain[s.pos]) continue;
      if (s.team == 0) {
        a++;
      } else {
        b++;
      }
    }
    return a <= g.limit[0] && b <= g.limit[1];
  }

  /// 한 경기에서 두세 사람의 자리를 돌려 본다. 받아들이지 않으면 되돌린다.
  /// 셋을 돌리는 건 '대기 → 리베로 → 아포짓 → 대기' 처럼 둘만 바꿔서는 못 가는
  /// 배치가 있어서다. [heat] 가 클수록 나빠져도 봐준다.
  double _trySwap(double heat) {
    final k = _rnd.nextInt(_games.length);
    final g = _games[k];
    if (!g.swappable) return 0;
    final n = g.seats.length;
    // 돌릴 자리 번호. n 이상이면 대기석.
    final at = [
      _rnd.nextInt(n),
      if (_rnd.nextBool()) _rnd.nextInt(n),
      _rnd.nextInt(n + g.bench.length),
    ];
    final len = at.length;
    if (at[0] == at[1] || at[0] == at[len - 1]) return 0;
    if (len == 3 && at[1] == at[2]) return 0;
    final who = [for (final x in at) x < n ? g.seats[x].who : g.bench[x - n]];
    final next = [for (var i = 0; i < len; i++) who[(i + 1) % len]];
    for (var i = 0; i < len; i++) {
      if (at[i] >= n) continue;
      if (!_canSit(g, next[i], g.seats[at[i]])) return 0;
      // 남자겜 · 여자겜은 인원 규칙이 걸려 있어 같은 성별끼리만 바꾼다.
      if (g.g.kind.isNotEmpty &&
          _men[next[i]].p.gender != _men[who[i]].p.gender) {
        return 0;
      }
    }

    double local() => who.fold(_gameCost(g), (c, w) => c + _manCost(w));
    double put(List<int> list) {
      var c = 0.0;
      for (final x in at) {
        if (x < n) c += _stand(g, x);
      }
      for (var i = 0; i < len; i++) {
        final m = _men[list[i]];
        if (at[i] < n) {
          c += _sit(g, at[i], list[i]);
          m.on[k] = _On.court;
          m.at[k] = g.seats[at[i]].pos;
        } else {
          g.bench[at[i] - n] = list[i];
          m.on[k] = _On.bench;
          m.at[k] = -1;
        }
      }
      return c;
    }

    final was = local();
    var d = put(next);
    d += local() - was;
    if (_offOk(g) && (d <= 0 || _rnd.nextDouble() < exp(-d / heat))) return d;
    put(who);
    return 0;
  }

  List<(List<int>, List<int>)> _keep() => [
    for (final g in _games) ([for (final s in g.seats) s.who], [...g.bench]),
  ];
  late List<(List<int>, List<int>)> _best;

  /// 고르게 만들고 가장 좋았던 점수를 돌려준다.
  double improve() {
    var cost = _total(), low = cost;
    _best = _keep();
    if (!_games.any((g) => g.swappable)) return low;
    for (var i = 0; i < _swaps; i++) {
      // 처음엔 나빠지는 교환도 받아 주다가 점점 까다로워진다.
      cost += _trySwap(_heat * pow(_cool, i / _swaps));
      if (cost < low - 1e-6) {
        low = cost;
        _best = _keep();
      }
    }
    return low;
  }

  /// 가장 좋았던 자리를 되쓴 라운드들.
  List<RoundResult> result() {
    PlayerRef ref(int w) => PlayerRef(id: _men[w].p.id, name: _men[w].p.name);
    var k = 0;
    return [
      for (final r in rounds)
        r.copyWith(
          games: [
            for (final g in r.games)
              () {
                final box = _games[k];
                final (who, bench) = _best[k];
                k++;
                if (!box.swappable) return g;
                final teams = [for (final t in g.teams) List.of(t)];
                final fit = [0, 0], off = [0, 0];
                for (var i = 0; i < who.length; i++) {
                  final s = box.seats[i];
                  teams[s.team][s.index] = teams[s.team][s.index].withPlayer(
                    ref(who[i]),
                  );
                  final v = _men[who[i]].fit[s.pos];
                  fit[s.team] += v;
                  if (v < 2) off[s.team]++;
                }
                return g.reseated(
                  teams: teams,
                  bench: [for (final w in bench) ref(w)],
                  nonMain: off,
                  fitGap:
                      (fit[0] / max(1, box.teams[0].length) -
                              fit[1] / max(1, box.teams[1].length))
                          .abs(),
                );
              }(),
          ],
        ),
    ];
  }
}
