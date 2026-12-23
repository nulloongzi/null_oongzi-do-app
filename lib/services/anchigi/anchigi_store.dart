// anchigi_store.dart — 안치기 전체 상태. 원본 anchigi.html의 전역 변수 + persist() 포팅.
// 상태 조각이 서로 얽혀 있어(설정 변경 → 뽑기 결과 폐기 등) 하나의 ChangeNotifier로 묶는다.
// 저장은 SharedPreferences + JSON, 키는 웹과 동일한 'anchigi.{name}.v1' 체계.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/anchigi/anchigi_constants.dart';
import '../../models/anchigi/anchigi_day.dart';
import '../../models/anchigi/anchigi_player.dart';
import '../../models/anchigi/anchigi_round.dart';
import '../../models/anchigi/anchigi_schedule.dart';
import 'anchigi_day_planner.dart';
import 'anchigi_solver.dart';
import 'anchigi_summary.dart';

String _key(String n) => 'anchigi.$n.v1';

class AnchigiStore extends ChangeNotifier {
  List<AnchigiPlayer> players = [];
  Map<String, AnchigiStat> stat = {};
  int round = 1;
  List<PastRound> pastRounds = [];
  int nGames = 3;
  String mode = 'abc';

  /// 배치 우선순위: 'custom'(맞춘 자리 우선) | 'variety'(다양성 우선).
  String prio = 'custom';

  /// 팀당 실험 자리 수. null이면 우선순위의 기본값.
  int? flexSlots;

  /// 신청 포지션 다 해보기 — 각자 고른 주 · 가능 자리를 그날 한 번씩은 서 보게 한다.
  bool tryAll = false;

  /// 추가 기능 '성별'. 꺼져 있으면 칸도 안 보이고 배치에도 쓰지 않는다
  /// (적어 둔 값은 남아 있어 다시 켜면 돌아온다).
  bool useTags = false;

  /// 경기 순번마다 '' 혼성 · 'm' 남자겜 · 'f' 여자겜(자유 편성 전용).
  List<String> gameKinds = [];

  /// 9인제 자유 편성의 팀별 인원 [A, B]. 9 면 포메이션 그대로.
  List<int> teamCounts = [kTeamSizeMax, kTeamSizeMax];

  /// 종목: 'v6' | 'v9'.
  String sport = 'v6';

  /// 6인제 전술: '5-1'(세터 1) | '6-2'(세터 2, 전위 세터는 라이트).
  String tactic = '5-1';

  /// 날짜 기능 전에 보관해 둔 지난 모임(보기 · 지우기만).
  List<AnchigiMeet> meets = [];

  /// 날짜별 안치기. [players] · [stat] · [round] · [pastRounds] 는 지금 연 날짜의
  /// 작업본이고, 저장할 때 그 날짜 칸에 되돌려 쓴다. 설정은 모든 날짜가 같이 쓴다.
  List<AnchigiDay> days = [];

  /// 지금 연 날짜의 id.
  String dayId = '';

  /// 결과를 코트 대신 목록으로 볼지.
  bool compact = false;

  List<String> allowed = [for (final t in kTemplates) t.id];
  AnchigiSchedule schedule = AnchigiSchedule();

  /// 아직 확정하지 않은 뽑기 결과. 설정을 건드리면 폐기된다.
  RoundResult? current;

  /// 뽑기 진행 중(버튼 비활성화용).
  bool drawing = false;

  /// 마지막 뽑기 실패 사유. 성공하면 비워진다.
  List<InfeasibleReason> failure = [];

  /// 이름 강조용으로 선택된 선수.
  String? picked;

  bool loaded = false;

  SharedPreferences? _prefs;

  // ── 파생 ──────────────────────────────────────────────────────────────────

  List<AnchigiPlayer> get present => players.where((p) => p.here).toList();

  AnchigiStat statOf(String id) => stat[id] ??= AnchigiStat();

  /// 이 종목 · 전술에서 허용된 구성(비면 첫 구성으로 폴백).
  List<AnchigiTemplate> get templates {
    final mine = templatesOfSport(sport, tactic);
    final r = mine.where((t) => allowed.contains(t.id)).toList();
    return r.isEmpty ? [mine.first] : r;
  }

  /// 이 종목의 자리 목록.
  List<String> get seats => posOfSport(sport);

  /// 인원·자리가 모자라 빈자리가 생길 상황인지(뽑기를 막지는 않는다).
  bool get shortHanded => _solver().shortHanded();

  int get maxRounds => schedule.maxRounds(nGames);

  /// 뽑기 전 사전 진단(불가능하면 이유 목록).
  List<InfeasibleReason> get diagnosis => _solver().diagnose();

  AnchigiSolver _solver() => AnchigiSolver(_request());

  SolveRequest _request() => SolveRequest(
    present: [
      for (final p in present)
        if (useTags) p.copy() else p.copy()..gender = null,
    ],
    stat: {for (final e in stat.entries) e.key: e.value.copy()},
    round: round,
    nGames: nGames,
    mode: mode,
    prio: prio,
    sport: sport,
    tactic: tactic,
    flexSlots: flexSlots,
    tryAll: tryAll,
    allowed: List<String>.from(allowed),
    schedule: schedule.copy(),
    gameKinds: useTags ? List<String>.from(gameKinds) : const [],
    teamSizes: List<int>.from(teamCounts),
    missed: _missedGames(),
    benchStreak: {for (final p in present) p.id: benchStreakOf(p.id)},
  );

  /// 이 날짜에 치른 경기 중 자리에 없던 경기 수(늦게 옴 · 불참). 출전을 '있었던 경기 중
  /// 뛴 비율'로 맞추는 데 쓴다. 기록이 비워진 옛 저장본이면 가장 오래 있던 사람으로 센다.
  Map<String, int> _missedGames() {
    var total = pastRounds.fold(0, (n, r) => n + r.games.length);
    for (final s in stat.values) {
      total = max(total, s.play + s.bench);
    }
    return {
      for (final p in present)
        p.id: max(
          0,
          total - (stat[p.id]?.play ?? 0) - (stat[p.id]?.bench ?? 0),
        ),
    };
  }

  /// 확정한 경기까지 이어서 몇 경기째 쉬는 중인지. 라운드가 바뀌어도 이어 센다 —
  /// 라운드마다 0으로 돌리면 마지막 경기와 다음 첫 경기를 내리 쉬는 걸 못 본다.
  /// 자리에 없던 경기(불참 · 먼저 감)를 만나면 거기서 끊는다. (웹과 같음)
  int benchStreakOf(String id) {
    var n = 0;
    for (final r in pastRounds.reversed) {
      for (final g in r.games.reversed) {
        if (!g.bench.any((b) => b.id == id)) return n;
        n++;
      }
    }
    return n;
  }

  /// 이번 라운드에서 대기하게 될 인원 범위(표시용).
  (int, int) get benchRange {
    final n = present.length;
    final (small, big) = _solver().courtSpan;
    var lo = n - big;
    var hi = n - small;
    if (lo < 0) lo = 0;
    if (hi < 0) hi = 0;
    return (lo, hi);
  }

  // ── 저장 ──────────────────────────────────────────────────────────────────

  Future<void> load() async {
    final sp = _prefs = await SharedPreferences.getInstance();

    T read<T>(String name, T fallback, T Function(dynamic) parse) {
      final raw = sp.getString(_key(name));
      if (raw == null || raw.isEmpty) return fallback;
      try {
        return parse(jsonDecode(raw));
      } catch (_) {
        return fallback;
      }
    }

    players = read('players', <AnchigiPlayer>[], (v) {
      return (v as List)
          .map(
            (e) => AnchigiPlayer.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
    });
    stat = read('stat', <String, AnchigiStat>{}, (v) {
      final m = <String, AnchigiStat>{};
      (v as Map).forEach((k, e) {
        if (k is String) {
          m[k] = AnchigiStat.fromJson(Map<String, dynamic>.from(e as Map));
        }
      });
      return m;
    });
    round = read('round', 1, (v) => (v as num).toInt());
    nGames = read('ngames', 3, (v) => (v as num).toInt());
    mode = read('mode', 'abc', (v) => v as String);
    sport = read('sport', 'v6', (v) => v as String);
    if (!kSports.contains(sport)) sport = 'v6';
    tactic = read('tactic', '5-1', (v) => v as String);
    if (!kTactics.contains(tactic)) tactic = '5-1';
    compact = read('compact', false, (v) => v as bool);
    meets = read('meets', <AnchigiMeet>[], (v) {
      return (v as List)
          .map((e) => AnchigiMeet.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    });

    // 배치 우선순위 2단계 + 실험 자리. 예전 게임 성격 4단계를 여기로 접는다.
    final rawPrio = read<String?>('prio', null, (v) => v as String?);
    flexSlots = read<int?>('flex', null, (v) => (v as num?)?.toInt());
    tryAll = read<bool>('tryall', false, (v) => v == true);
    useTags = read<bool>('gtags', false, (v) => v == true);
    gameKinds = read('gkinds', <String>[], _readKinds);
    teamCounts = read('tsize', teamCounts, _readCounts);
    if (rawPrio == null) {
      final oldFeel = read<String?>('feel', null, (v) => v as String?);
      final moved = kFeelToPrio[oldFeel];
      prio = moved?.$1 ?? 'custom';
      flexSlots ??= moved?.$2;
    } else {
      prio = rawPrio;
    }

    final allIds = [for (final t in kTemplates) t.id];
    allowed = read('tpl', allIds, (v) {
      final l = (v as List).map((e) => e as String).toList();
      return l.isEmpty ? allIds : l;
    });
    // 5-1 구성만 들어 있는 저장본은 새 구성(6-2 · 9인제)을 아직 모르는 것이다.
    // 그때만 켜 준다 — 사용자가 끈 구성을 매번 되살리면 안 된다.
    const legacy = ['mb2', 'mb1li', 'mb2li'];
    final knowsNew = allowed.any((id) => !legacy.contains(id));
    if (!knowsNew) {
      for (final id in allIds) {
        if (!allowed.contains(id)) allowed.add(id);
      }
    }
    schedule = read(
      'schedule',
      AnchigiSchedule(),
      (v) => AnchigiSchedule.fromJson(Map<String, dynamic>.from(v as Map)),
    );
    pastRounds = read('past', <PastRound>[], (v) {
      return (v as List)
          .map((e) => PastRound.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
    });

    days = read('days', <AnchigiDay>[], (v) {
      return (v as List)
          .map((e) => AnchigiDay.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((d) => d.id.isNotEmpty)
          .toList();
    });
    final savedDay = read<String?>('day', null, (v) => v as String?);
    if (days.isEmpty) {
      // 날짜 기능 전의 저장본 — 쓰던 명단 · 기록을 '날짜 미정' 하나로 옮긴다.
      // 처음 쓰는 사람은 오늘 날짜로 시작한다.
      final had = players.isNotEmpty || pastRounds.isNotEmpty || round > 1;
      final d = AnchigiDay(
        id: genPlayerId(),
        date: had ? '' : todayStr(),
        players: players,
        stat: stat,
        round: round,
        past: pastRounds,
      );
      days = [d];
      dayId = d.id;
    } else {
      final d = dayById(savedDay) ?? days.first;
      dayId = d.id;
      _openDay(d);
    }

    if (!kPrios.contains(prio)) prio = 'custom';
    if (mode != 'abc' && mode != 'free') mode = 'abc';
    if (nGames < 1 || nGames > 6) nGames = 3;
    _syncSport();

    loaded = true;
    notifyListeners();
  }

  Future<void> persist() async {
    final sp = _prefs ??= await SharedPreferences.getInstance();
    await sp.setString(
      _key('players'),
      jsonEncode(players.map((p) => p.toJson()).toList()),
    );
    await sp.setString(
      _key('stat'),
      jsonEncode({for (final e in stat.entries) e.key: e.value.toJson()}),
    );
    await sp.setString(_key('round'), jsonEncode(round));
    await sp.setString(_key('ngames'), jsonEncode(nGames));
    await sp.setString(_key('mode'), jsonEncode(mode));
    await sp.setString(_key('prio'), jsonEncode(prio));
    await sp.setString(_key('flex'), jsonEncode(flexSlots));
    await sp.setString(_key('tryall'), jsonEncode(tryAll));
    await sp.setString(_key('gtags'), jsonEncode(useTags));
    await sp.setString(_key('gkinds'), jsonEncode(gameKinds));
    await sp.setString(_key('tsize'), jsonEncode(teamCounts));
    await sp.setString(_key('sport'), jsonEncode(sport));
    await sp.setString(_key('tactic'), jsonEncode(tactic));
    await sp.setString(_key('compact'), jsonEncode(compact));
    await sp.setString(
      _key('meets'),
      jsonEncode(meets.map((m) => m.toJson()).toList()),
    );
    await sp.setString(_key('tpl'), jsonEncode(allowed));
    await sp.setString(_key('schedule'), jsonEncode(schedule.toJson()));
    await sp.setString(
      _key('past'),
      jsonEncode(pastRounds.map((r) => r.toJson()).toList()),
    );
    _syncDay();
    await sp.setString(
      _key('days'),
      jsonEncode(days.map((d) => d.toJson()).toList()),
    );
    await sp.setString(_key('day'), jsonEncode(dayId));
  }

  // ── 날짜 ──────────────────────────────────────────────────────────────────

  AnchigiDay? dayById(String? id) {
    for (final d in days) {
      if (d.id == id) return d;
    }
    return null;
  }

  AnchigiDay get currentDay => dayById(dayId) ?? days.first;

  /// 날짜순(가까운 날 먼저), 날짜 미정은 맨 뒤.
  List<AnchigiDay> get sortedDays => sortDays(days);

  void _openDay(AnchigiDay d) {
    players = d.players;
    stat = d.stat;
    round = d.round;
    pastRounds = d.past;
    _stopEdit();
    // 뽑아 둔 배치가 지금 라운드 것이면 이어서 보여 준다(앱이 꺼졌다 켜져도).
    current = (d.current != null && d.current!.round == d.round)
        ? d.current
        : null;
    failure = [];
  }

  void _syncDay() {
    final d = dayById(dayId);
    if (d == null) return;
    d.players = players;
    d.stat = stat;
    d.round = round;
    d.past = pastRounds;
    d.current = current;
  }

  /// 다른 날짜의 안치기를 연다. 뽑아 둔 결과는 그 날짜 것이 아니라 버린다.
  void switchDay(String id) {
    final d = dayById(id);
    if (d == null || id == dayId) return;
    _syncDay();
    dayId = id;
    // 그 날짜에 뽑아 둔 배치는 그대로 연다(_openDay) — 버리지 않는다.
    _openDay(d);
    _syncSport();
    picked = null;
    _commitChange();
  }

  /// 새 날짜를 만들고 연다. [copyRoster] 면 지금 명단을 자리 · 고정째 가져오되
  /// 참석 · 일찍 가는 시간은 그날 다시 정하게 비운다.
  void addDay(String date, String title, {bool copyRoster = false}) {
    final d = AnchigiDay(
      id: genPlayerId(),
      date: date,
      title: title.trim(),
      players: copyRoster
          ? [
              for (final p in players)
                p.copy()
                  ..here = true
                  ..leave = null
                  ..come = null,
            ]
          : [],
    );
    days.add(d);
    _syncDay();
    dayId = d.id;
    _openDay(d);
    _syncSport();
    picked = null;
    _invalidate();
    _commitChange();
  }

  void editDay(String date, String title) {
    final d = currentDay;
    d.date = date;
    d.title = title.trim();
    _commitChange();
  }

  /// 지금 연 날짜를 지운다. 마지막 하나는 지울 수 없다.
  bool deleteDay() {
    if (days.length <= 1) return false;
    days.removeWhere((d) => d.id == dayId);
    final next = sortedDays.first;
    dayId = next.id;
    _openDay(next);
    _syncSport();
    picked = null;
    _commitChange();
    return true;
  }

  /// 설정을 바꾸면 이미 뽑아둔 결과는 무효가 된다(원본과 동일).
  void _invalidate() {
    current = null;
    _stopEdit();
    failure = [];
  }

  /// 상태가 바뀔 때마다 오른다 — 뽑는 사이 바뀌었는지 본다.
  int _rev = 0;

  void _commitChange() {
    _rev++;
    notifyListeners();
    persist();
  }

  // ── 설정 ──────────────────────────────────────────────────────────────────

  void setMode(String v) {
    if (mode == v) return;
    mode = v;
    _invalidate();
    _commitChange();
  }

  void setPrio(String v) {
    if (prio == v) return;
    prio = v;
    // 실험 자리는 우선순위마다 기본값이 달라 되돌린다.
    flexSlots = null;
    _invalidate();
    _commitChange();
  }

  /// 뽑아 둔 배치 — 이번 라운드와, 하루치로 뽑았으면 뒤 라운드까지.
  List<RoundResult> get plannedRounds => [?current, ...?current?.next];

  /// 다 해보기: 참석자마다 이번 라운드(뽑아 둔 배치)까지 쳐서 아직 안 서 본
  /// 신청 자리(주 · 가능). 웹 untriedLeft 와 같다.
  List<({String name, List<String> pos})> get untriedLeft {
    final done = <String, Set<String>>{};
    for (final p in present) {
      final st = stat[p.id];
      done[p.id] = {
        for (final q in posOfSport(sport))
          if ((st?.pos[q] ?? 0) > 0) q,
      };
    }
    for (final g in [for (final r in plannedRounds) ...r.games]) {
      for (final team in g.teams) {
        for (final a in team) {
          if (!a.empty) done[a.id]?.add(a.pos);
        }
      }
    }
    final out = <({String name, List<String> pos})>[];
    for (final p in present) {
      final m = posOfSport(
        sport,
      ).where((q) => p.fitOf(q) >= 1 && !done[p.id]!.contains(q)).toList();
      if (m.isNotEmpty) out.add((name: p.name, pos: m));
    }
    return out;
  }

  void setTryAll(bool v) {
    if (tryAll == v) return;
    tryAll = v;
    _invalidate();
    _commitChange();
  }

  /// 저장본 · 백업의 경기 종류 읽기. 모르는 값은 혼성으로 본다
  /// (웹 저장본에는 안 누른 순번이 null 로 남는다).
  static List<String> _readKinds(dynamic v) => [
    if (v is List)
      for (final k in v) kGameKinds.contains(k) ? k as String : '',
  ];

  static List<int> _readCounts(dynamic v) => [
    for (var i = 0; i < 2; i++)
      if (v is List &&
          v.length > i &&
          v[i] is num &&
          (v[i] as num) >= kTeamSizeMin &&
          (v[i] as num) <= kTeamSizeMax)
        (v[i] as num).toInt()
      else
        kTeamSizeMax,
  ];

  String kindOf(int gi) => gi < gameKinds.length ? gameKinds[gi] : '';

  /// 경기 종류 순환: 혼성 → 남자겜 → 여자겜 → 혼성.
  void cycleGameKind(int gi) {
    final next =
        kGameKinds[(kGameKinds.indexOf(kindOf(gi)) + 1) % kGameKinds.length];
    gameKinds = [
      for (var i = 0; i < max(gameKinds.length, gi + 1); i++)
        i == gi ? next : kindOf(i),
    ];
    _invalidate();
    _commitChange();
  }

  void setUseTags(bool v) {
    if (useTags == v) return;
    useTags = v;
    _invalidate();
    _commitChange();
  }

  /// 9인제 자유 편성의 팀 인원. [team] 은 0(A) · 1(B).
  void setTeamCount(int team, int n) {
    if (n < kTeamSizeMin || n > kTeamSizeMax || teamCounts[team] == n) return;
    teamCounts = [...teamCounts]..[team] = n;
    _invalidate();
    _commitChange();
  }

  void setFlexSlots(int v) {
    if (flexSlots == v) return;
    flexSlots = v;
    _invalidate();
    _commitChange();
  }

  /// 종목 전환. 가능 자리가 종목별로 갈리므로 명단을 다시 맞춘다.
  void setSport(String v) {
    if (sport == v || !kSports.contains(v)) return;
    sport = v;
    flexSlots = null;
    _syncSport();
    _invalidate();
    _commitChange();
  }

  /// 6인제 전술 전환(5-1 ↔ 6-2).
  void setTactic(String v) {
    if (tactic == v || !kTactics.contains(v)) return;
    tactic = v;
    _invalidate();
    _commitChange();
  }

  void setCompact(bool v) {
    if (compact == v) return;
    compact = v;
    notifyListeners();
    persist();
  }

  /// 명단의 자리 판정이 현재 종목을 따르게 한다.
  void _syncSport() {
    for (final p in players) {
      p.sport = sport;
    }
  }

  /// 팀당 실험 자리 수(설정 안 했으면 우선순위 기본값).
  int get flexSlotsEffective {
    final v = flexSlots ?? prioOf(prio).flex;
    return v < 0 ? 0 : (v > kMaxBudget ? kMaxBudget : v);
  }

  void setNGames(int v) {
    if (nGames == v) return;
    nGames = v;
    _invalidate();
    _commitChange();
  }

  /// 구성 토글. 이 종목 · 전술에서 마지막 하나 남은 구성은 끌 수 없다.
  void toggleTemplate(String id) {
    if (allowed.contains(id)) {
      final onNow = templatesOfSport(
        sport,
        tactic,
      ).where((t) => allowed.contains(t.id)).length;
      if (onNow <= 1) return;
      allowed = allowed.where((t) => t != id).toList();
    } else {
      // kTemplates 순서를 유지해야 표시가 흔들리지 않는다.
      allowed = kTemplates
          .map((t) => t.id)
          .where((t) => t == id || allowed.contains(t))
          .toList();
    }
    _invalidate();
    _commitChange();
  }

  void setSchedule({
    String? start,
    String? warmup,
    String? end,
    int? perGame,
    int? rest,
  }) {
    schedule.start = start ?? schedule.start;
    schedule.warmup = warmup ?? schedule.warmup;
    schedule.end = end ?? schedule.end;
    schedule.perGame = perGame ?? schedule.perGame;
    schedule.rest = rest ?? schedule.rest;
    _invalidate();
    _commitChange();
  }

  // ── 명단 ──────────────────────────────────────────────────────────────────

  void addPlayer(String name, Map<String, String> tier) {
    final p = AnchigiPlayer(
      id: genPlayerId(),
      name: name.trim(),
      tier: Map<String, String>.from(tier),
      sport: sport,
    )..normalize();
    players.add(p);
    _invalidate();
    _commitChange();
  }

  /// 여러 명 한 번에 — 줄바꿈 · 쉼표 · 가운뎃점으로 끊어 넣는다.
  /// 이름만 적으면 자리는 안 고른 채('어디든') 들어가 바로 뽑을 수 있고,
  /// '남/홍길동 세터 차' 처럼 성별 · 포지션을 같이 적어도 된다.
  int addPlayers(String raw) {
    final names = raw
        .split(RegExp(r'[\n,·]+'))
        .map((x) => x.trim())
        .where((x) => x.isNotEmpty)
        .toList();
    if (names.isEmpty) return 0;
    // 성별을 적어 넣었으면 쓰겠다는 뜻이니 추가 기능을 켠다.
    if (names.any((n) => parseBulkLine(n).gender != null)) useTags = true;
    for (final n in names) {
      players.add(parseBulkLine(n, sport: sport));
    }
    _invalidate();
    _commitChange();
    return names.length;
  }

  /// 📌 — 주 자리에 고정. '어디든'인 사람은 고정할 자리가 없어 무시한다.
  void togglePin(String id) {
    final p = players.firstWhere((q) => q.id == id);
    if (p.pin[sport] != null) {
      p.pin.remove(sport);
    } else {
      if (p.isFlex) return;
      final m = p.mainPos;
      if (m == null) return;
      p.pin[sport] = m;
    }
    _invalidate();
    _commitChange();
  }

  void setPinTeam(String id, int? team) {
    final p = players.firstWhere((q) => q.id == id);
    p.pinTeam = team;
    _invalidate();
    _commitChange();
  }

  bool hasName(String name) => players.any((p) => p.name.trim() == name.trim());

  void removePlayer(String id) {
    players.removeWhere((p) => p.id == id);
    stat.remove(id);
    for (final st in stat.values) {
      st.mates.remove(id);
    }
    if (picked == id) picked = null;
    _invalidate();
    _commitChange();
  }

  /// 이름 바꾸기. 이미 뽑은 배치 · 지난 라운드에 찍힌 이름도 같이 고친다
  /// (기록은 id 로 묶여 있어 그대로 이어진다).
  void renamePlayer(String id, String name) {
    final v = name.trim();
    final p = players.firstWhere((q) => q.id == id);
    if (v.isEmpty || v == p.name) return;
    p.name = v;
    GameResult fix(GameResult g) => GameResult.fromJson(
      _renamed(g.toJson(), id, v) as Map<String, dynamic>,
    );
    pastRounds = [
      for (final r in pastRounds)
        PastRound(
          round: r.round,
          games: r.games.map(fix).toList(),
          mode: r.mode,
          sport: r.sport,
        ),
    ];
    final c = current;
    RoundResult fixRound(RoundResult r) => r.copyWith(
      games: r.games.map(fix).toList(),
      next: r.next?.map(fixRound).toList(),
    );
    if (c != null) current = fixRound(c);
    _stopEdit(); // 되돌리면 옛 이름이 살아난다
    _commitChange();
  }

  /// JSON 트리에서 id 가 맞는 자리 · 이름표의 이름('n')을 바꾼다.
  static dynamic _renamed(dynamic v, String id, String name) {
    if (v is List) return [for (final e in v) _renamed(e, id, name)];
    if (v is Map) {
      final m = <String, dynamic>{
        for (final e in v.entries) e.key as String: _renamed(e.value, id, name),
      };
      if (m['id'] == id && m.containsKey('n')) m['n'] = name;
      return m;
    }
    return v;
  }

  void setHere(String id, bool v) {
    players.firstWhere((q) => q.id == id).here = v;
    _invalidate();
    _commitChange();
  }

  void setAllHere(bool v) {
    for (final p in players) {
      p.here = v;
    }
    _invalidate();
    _commitChange();
  }

  /// ☕ 라운드 첫 경기 쉬기 켜기/끄기.
  void toggleRestFirst(String id) {
    final p = players.firstWhere((q) => q.id == id);
    p.restFirst = !p.restFirst;
    _invalidate();
    _commitChange();
  }

  /// 성별 순환: 없음 → 남 → 여 → 없음.
  void cycleGender(String id) {
    final p = players.firstWhere((q) => q.id == id);
    p.gender = switch (p.gender) {
      null => 'm',
      'm' => 'f',
      _ => null,
    };
    _invalidate();
    _commitChange();
  }

  void setLeave(String id, String? leave) {
    players.firstWhere((q) => q.id == id).leave = leave;
    _invalidate();
    _commitChange();
  }

  void setCome(String id, String? come) {
    players.firstWhere((q) => q.id == id).come = come;
    _invalidate();
    _commitChange();
  }

  void clearRoster() {
    players = [];
    stat = {};
    picked = null;
    _invalidate();
    _commitChange();
  }

  /// 포지션 칩 순환: 없음 → (주가 있으면 가능, 없으면 주) → 도전 → 없음.
  /// 주를 지우면 남은 포지션 중 첫 번째가 자동 승격되고,
  /// 포지션이 하나뿐이면 지울 수 없다.
  void cycleTier(String id, String pos) {
    final p = players.firstWhere((q) => q.id == id);
    // 저장된 티어를 본다 — '어디든'을 주 자리로 보정하면 첫 클릭이 먹지 않는다.
    final t = p.rawTier(pos);

    if (t == null) {
      p.tier[pos] = p.mainCount > 0 ? 'sub' : 'main';
    } else if (t == 'main') {
      // 마지막 한 자리까지 뺄 수 있다 — 다 빼면 '어디든'으로 돌아간다.
      p.tier.remove(pos);
      final rest = seats.where((q) => p.tier[q] != null).toList();
      if (rest.isNotEmpty && p.mainCount == 0) p.tier[rest.first] = 'main';
    } else if (t == 'sub') {
      p.tier[pos] = 'want';
    } else {
      p.tier.remove(pos);
    }

    // 고정해 둔 자리를 스스로 지웠으면 고정도 같이 풀린다.
    final pinnedSeat = p.pin[sport];
    if (pinnedSeat != null && p.tier[pinnedSeat] == null) p.pin.remove(sport);

    p.normalize();
    _invalidate();
    _commitChange();
  }

  /// ☆ — 이 포지션을 주 포지션으로. 기존 주는 가능으로 내린다.
  void promoteTier(String id, String pos) {
    final p = players.firstWhere((q) => q.id == id);
    if (p.rawTier(pos) == null || p.rawTier(pos) == 'main') return;
    // 이 종목 자리만 내린다 — 다른 종목의 주 자리는 건드리지 않는다.
    for (final q in seats) {
      if (p.tier[q] == 'main') p.tier[q] = 'sub';
    }
    p.tier[pos] = 'main';
    _invalidate();
    _commitChange();
  }

  void pick(String? id) {
    picked = (picked == id) ? null : id;
    notifyListeners();
  }

  // ── 뽑기 / 확정 ───────────────────────────────────────────────────────────

  /// 하루치 뽑기로 한꺼번에 나올 라운드 수. 끝나는 시각을 모르면 1.
  int get roundsLeft {
    final mr = maxRounds;
    return mr >= 99 ? 1 : max(1, mr - round + 1);
  }

  /// 하루치를 뽑는 중(버튼 문구용).
  bool drawingDay = false;

  /// 이번 라운드 배치를 뽑는다. 솔버가 무거워 Isolate에서 돌린다.
  Future<void> draw() => _run(false);

  /// 남은 라운드를 한꺼번에 뽑는다(웹 drawDay).
  Future<void> drawDay() => _run(true);

  Future<void> _run(bool day) async {
    if (drawing) return;
    drawing = true;
    drawingDay = day;
    final rev = _rev;
    _stopEdit();
    failure = [];
    notifyListeners();

    RoundResult? r;
    try {
      if (day) {
        final l = await compute(planDayIsolate, _request());
        r = l?.first.copyWith(next: l.sublist(1));
      } else {
        r = await compute(solveRoundIsolate, _request());
      }
    } catch (_) {
      r = null;
    }

    drawing = false;
    drawingDay = false;
    // 뽑는 사이 명단 · 설정 · 날짜를 건드렸으면 옛 조건의 결과라 버린다.
    if (rev != _rev) {
      notifyListeners();
      return;
    }
    current = r;
    // 사전 진단은 통과했는데 못 뽑은 경우 — 조합 자체가 안 나온 것.
    failure = r == null ? const [InfeasibleReason('generic')] : [];
    notifyListeners();
    // 뽑자마자 저장 — 배치를 캡처해 단톡에 보내는 사이 앱이 꺼져도 남게.
    await persist();
  }

  /// 하루치를 뽑아 뒀을 때 오늘 전체가 얼마나 고른지. 뒤 라운드가 없으면 null.
  /// 늦게 오거나 먼저 가는 사람은 출전 수가 적은 게 맞으니 출전 범위에서 뺀다.
  ({int restTwice, int mates, int lo, int hi})? get dayBalance {
    if (current?.next?.isNotEmpty != true) return null;
    final sum = summarizeRounds([
      for (final r in pastRounds)
        (round: r.round, games: r.games, sport: r.sport),
      for (final r in plannedRounds)
        (round: r.round, games: r.games, sport: r.sport),
    ], const []);
    final full = sum.rows.where((r) => !r.cells.contains(''));
    final plays = (full.isEmpty ? sum.rows : full).map((r) => r.play);
    return (
      restTwice: sum.restTwice,
      mates: sum.pairs.top,
      lo: plays.reduce(min),
      hi: plays.reduce(max),
    );
  }

  // ── 뽑은 배치에서 사람 바꾸기 ────────────────────────────────────────────
  // 확정 전의 배치(current)만 고친다. 기록은 확정할 때 배치에서 세므로 바꾼 대로 쌓인다.

  /// 바꾸는 중인지.
  bool editing = false;

  /// 먼저 고른 자리와 그 경기 번호.
  ({int game, SeatRef seat})? editPick;

  final List<RoundResult> _editUndo = [];
  bool get canUndoEdit => editing && _editUndo.isNotEmpty;

  void setEditing(bool v) {
    if (v && current == null) return;
    _stopEdit();
    editing = v;
    picked = null;
    notifyListeners();
  }

  void _stopEdit() {
    editing = false;
    editPick = null;
    _editUndo.clear();
  }

  /// 자리를 누른다. 같은 경기에서 두 번째로 누른 자리와 사람을 맞바꾼다.
  void tapSeat(int game, SeatRef seat) {
    final c = current;
    if (!editing || c == null) return;
    final from = editPick;
    final isOut = seat.index < 0;
    if (from == null ||
        from.game != game ||
        (from.seat.team == benchTeam && seat.team == benchTeam)) {
      // 뺄 사람을 먼저 고르지 않은 '대기로 빼기'는 아무 일도 하지 않는다.
      final same = from?.game == game && from?.seat == seat;
      editPick = isOut || same ? null : (game: game, seat: seat);
      notifyListeners();
      return;
    }
    editPick = null;
    final next = from.seat == seat
        ? null
        : c.games[game].swapped(from.seat, seat);
    if (next == null) {
      notifyListeners();
      return;
    }
    _editUndo.add(c);
    current = c.copyWith(games: [...c.games]..[game] = next);
    _commitChange();
  }

  void undoEdit() {
    if (_editUndo.isEmpty) return;
    current = _editUndo.removeLast();
    editPick = null;
    _commitChange();
  }

  /// 명단에서 고르지 않은 자리에 선 사람들 — 막지 않고 알려만 준다.
  List<SlotAssign> offSeats(GameResult g) {
    final by = {for (final p in players) p.id: p};
    return [
      for (final team in g.teams)
        for (final a in team)
          if (!a.empty && by[a.id]?.pos.contains(a.pos) == false) a,
    ];
  }

  /// 뽑은 결과를 확정. 이때만 누적 기록이 쌓인다.
  void commit() {
    final c = current;
    if (c == null) return;
    tallyGames(c.games, stat);
    pastRounds.add(
      PastRound(round: c.round, games: c.games, mode: c.mode, sport: c.sport),
    );
    round++;
    // 하루치를 뽑아 뒀으면 다음 라운드가 바로 이어진다.
    final next = c.next ?? const [];
    current = next.isEmpty ? null : next.first.copyWith(next: next.sublist(1));
    _stopEdit();
    _commitChange();
  }

  /// 기록만 초기화. 명단은 남긴다(원본과 동일).
  void resetStats() {
    stat = {};
    round = 1;
    pastRounds = [];
    _invalidate();
    _commitChange();
  }

  // ── 지난 모임 / 백업 ──────────────────────────────────────────────────────

  static String todayStr() {
    final d = DateTime.now();
    final m = d.month.toString().padLeft(2, '0');
    final dd = d.day.toString().padLeft(2, '0');
    return '${d.year}-$m-$dd';
  }

  void deleteMeet(int index) {
    if (index < 0 || index >= meets.length) return;
    meets.removeAt(index);
    _commitChange();
  }

  /// 백업 JSON. 기기를 바꾸거나 앱을 지워도 명단·기록이 남게.
  String exportJson() {
    _syncDay();
    return jsonEncode({
      'app': 'anchigi',
      'v': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'players': players.map((p) => p.toJson()).toList(),
      'stat': {for (final e in stat.entries) e.key: e.value.toJson()},
      'round': round,
      'past': pastRounds.map((r) => r.toJson()).toList(),
      'meets': meets.map((m) => m.toJson()).toList(),
      'days': days.map((d) => d.toJson()).toList(),
      'day': dayId,
      'settings': {
        'sport': sport,
        'tactic': tactic,
        'mode': mode,
        'prio': prio,
        'flex': flexSlots,
        'tryAll': tryAll,
        'gtags': useTags,
        'gkinds': gameKinds,
        'tsize': teamCounts,
        'tpl': allowed,
        'ngames': nGames,
        'compact': compact,
        'schedule': schedule.toJson(),
      },
    });
  }

  /// 백업 JSON 을 그대로 덮어쓴다. 읽을 수 없으면 false.
  /// 먼저 전부 읽어 본 뒤에 바꾼다 — 중간에 터져 반쯤 덮어쓰면 안 된다.
  bool importJson(String raw) {
    Map<String, dynamic> d;
    try {
      final v = jsonDecode(raw);
      if (v is! Map) return false;
      d = Map<String, dynamic>.from(v);
    } catch (_) {
      return false;
    }
    if (d['players'] is! List) return false;

    final List<AnchigiPlayer> newPlayers;
    final newStat = <String, AnchigiStat>{};
    final List<PastRound> newPast;
    final List<AnchigiMeet> newMeets;
    final List<AnchigiDay> newDays;
    Map<String, dynamic> sg;
    try {
      sg = d['settings'] is Map
          ? Map<String, dynamic>.from(d['settings'] as Map)
          : <String, dynamic>{};
      newPlayers = (d['players'] as List)
          .map(
            (e) => AnchigiPlayer.fromJson(Map<String, dynamic>.from(e as Map)),
          )
          .toList();
      if (d['stat'] is Map) {
        (d['stat'] as Map).forEach((k, v) {
          if (k is String && v is Map) {
            newStat[k] = AnchigiStat.fromJson(Map<String, dynamic>.from(v));
          }
        });
      }
      newPast = (d['past'] as List? ?? [])
          .map((e) => PastRound.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      newMeets = (d['meets'] as List? ?? [])
          .map((e) => AnchigiMeet.fromJson(Map<String, dynamic>.from(e as Map)))
          .toList();
      newDays = (d['days'] as List? ?? [])
          .map((e) => AnchigiDay.fromJson(Map<String, dynamic>.from(e as Map)))
          .where((x) => x.id.isNotEmpty)
          .toList();
    } catch (_) {
      return false;
    }

    if (kSports.contains(sg['sport'])) sport = sg['sport'] as String;
    if (kTactics.contains(sg['tactic'])) tactic = sg['tactic'] as String;
    meets = newMeets;
    if (newDays.isNotEmpty) {
      days = newDays;
      final open =
          dayById(d['day'] is String ? d['day'] as String : null) ?? days.first;
      dayId = open.id;
      _openDay(open);
    } else {
      // 날짜 기능 전의 백업 — 그 명단 · 기록을 '날짜 미정' 하나로.
      final nd = AnchigiDay(
        id: genPlayerId(),
        players: newPlayers,
        stat: newStat,
        round: (d['round'] as num?)?.toInt() ?? 1,
        past: newPast,
      );
      days = [nd];
      dayId = nd.id;
      _openDay(nd);
    }

    final m = sg['mode'];
    if (m == 'abc' || m == 'free') mode = m as String;
    if (kPrios.contains(sg['prio'])) prio = sg['prio'] as String;
    flexSlots = (sg['flex'] as num?)?.toInt();
    tryAll = sg['tryAll'] == true;
    useTags = sg['gtags'] == true;
    gameKinds = _readKinds(sg['gkinds']);
    teamCounts = _readCounts(sg['tsize']);
    if (sg['compact'] is bool) compact = sg['compact'] as bool;
    final tpl = sg['tpl'];
    if (tpl is List && tpl.isNotEmpty) {
      allowed = tpl.map((e) => e.toString()).toList();
    }
    final ng = (sg['ngames'] as num?)?.toInt();
    if (ng != null && ng >= 1 && ng <= 6) nGames = ng;
    if (sg['schedule'] is Map) {
      schedule = AnchigiSchedule.fromJson(
        Map<String, dynamic>.from(sg['schedule'] as Map),
      );
    }
    _syncSport();
    _invalidate();
    _commitChange();
    return true;
  }
}
