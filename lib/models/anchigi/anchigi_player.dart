// anchigi_player.dart — 안치기 선수 모델. 원본 anchigi.html의 player 객체 포팅.
// tier에 키가 있으면 그 포지션 가능, 없으면 불가. pos는 tier에서 파생.
import 'dart:math';

import 'package:flutter/widgets.dart' show StringCharacters;

import 'anchigi_constants.dart';

int _idSeq = 0;
final Random _idRand = Random();

/// 원본 genId(): 'p' + 순번(36진) + '-' + 난수(36진).
String genPlayerId() {
  final seq = (_idSeq++).toRadixString(36);
  final rnd = (_idRand.nextDouble() * 1679616).floor().toRadixString(36);
  return 'p$seq-$rnd';
}

class AnchigiPlayer {
  String id;
  String name;

  /// 자리 → 티어('main'|'sub'|'want'). 키가 없으면 그 자리는 안 고른 것.
  /// 두 종목 자리를 한 맵에 담는다(키가 겹치지 않는다).
  Map<String, String> tier;

  /// 참석 여부.
  bool here;

  /// 퇴장 시각 'HH:MM'. null이면 끝까지.
  String? leave;

  /// 종목별 고정(📌) 자리. {'v6': 'S'} 처럼 진행하는 사람이 지정한다.
  Map<String, String> pin;

  /// 고정할 코어(0=A,1=B,2=C). null이면 자동.
  int? pinTeam;

  /// ☕ 라운드마다 첫 경기는 쉬고 싶은 사람(담타 등). 되도록 첫 경기 대기로 둔다 —
  /// 그 사람 없이는 자리가 비는 경우에만 들어간다.
  bool restFirst;

  /// 성별 'm' | 'f'. 안 정했으면 null. 남자겜 · 여자겜과 팀 나누기에만 쓴다.
  String? gender;

  /// 소속. 같은 소속끼리 한 팀으로 묶을 때 쓴다. 안 정했으면 null.
  String? group;

  /// 지금 보고 있는 종목. 가능 자리·티어가 이 값에 따라 갈린다.
  /// (웹의 전역 sport 와 같은 역할 — 스토어가 갈아 끼운다.)
  String sport;

  AnchigiPlayer({
    required this.id,
    required this.name,
    Map<String, String>? tier,
    this.here = true,
    this.leave,
    Map<String, String>? pin,
    this.pinTeam,
    this.restFirst = false,
    this.gender,
    this.group,
    this.sport = 'v6',
  }) : tier = tier ?? <String, String>{},
       pin = pin ?? <String, String>{};

  List<String> get _seats => posOfSport(sport);

  /// 이 종목 자리를 하나도 안 고른 사람 = '어디든'.
  /// 예전엔 자동으로 세터를 박아 넣어, 이름만 넣고 시작하면 전원 세터 전용이 됐다.
  bool get isFlex => !_seats.any((p) => tier[p] != null);

  /// 이 종목에서 설 수 있는 자리. 미지정이면 전 자리.
  List<String> get pos {
    final picked = _seats.where((p) => tier[p] != null).toList();
    return picked.isEmpty ? List<String>.from(_seats) : picked;
  }

  /// 솔버가 보는 티어. '어디든'인 사람은 모든 자리가 주 자리다.
  String? tierOf(String p) {
    if (!_seats.contains(p)) return null;
    if (isFlex) return 'main';
    return tier[p];
  }

  /// 저장된 티어 그대로. 명단 화면의 칩 조작은 이쪽을 봐야 첫 클릭이 주로 잡힌다.
  String? rawTier(String p) => tier[p];

  int fitOf(String p) => kFit[tierOf(p)] ?? 0;

  int get mainCount => _seats.where((p) => tier[p] == 'main').length;

  /// 이 종목의 주 자리(없으면 첫 가능 자리).
  String? get mainPos {
    for (final p in _seats) {
      if (tier[p] == 'main') return p;
    }
    return pos.isEmpty ? null : pos.first;
  }

  /// 이 종목에서 고정된 자리. 설 수 없는 자리면 고정으로 치지 않는다.
  String? get pinned {
    final v = pin[sport];
    return (v != null && pos.contains(v)) ? v : null;
  }

  void normalize() {
    tier.removeWhere((k, v) => !kAllPos.contains(k) || !kTiers.contains(v));
    pin.removeWhere((k, v) => !kSports.contains(k) || !kAllPos.contains(v));
    if (pinTeam != null && (pinTeam! < 0 || pinTeam! > 2)) pinTeam = null;
    if (gender != 'm' && gender != 'f') gender = null;
    final g = (group ?? '').trim();
    group = g.isEmpty ? null : g.characters.take(20).toString();
  }

  AnchigiPlayer copy() => AnchigiPlayer(
    id: id,
    name: name,
    tier: Map<String, String>.from(tier),
    here: here,
    leave: leave,
    pin: Map<String, String>.from(pin),
    pinTeam: pinTeam,
    restFirst: restFirst,
    gender: gender,
    group: group,
    sport: sport,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'tier': tier,
    'here': here,
    'leave': leave,
    if (pin.isNotEmpty) 'pin': pin,
    if (pinTeam != null) 'pinTeam': pinTeam,
    if (restFirst) 'restFirst': true,
    if (gender != null) 'g': gender,
    if (group != null) 'grp': group,
  };

  factory AnchigiPlayer.fromJson(Map<String, dynamic> j) {
    final rawTier = j['tier'];
    final tier = <String, String>{};
    if (rawTier is Map) {
      rawTier.forEach((k, v) {
        if (k is String && v is String) tier[k] = v;
      });
    } else if (j['pos'] is List) {
      // 레거시: pos 배열만 있던 시절 → 전부 main으로 승격.
      for (final p in (j['pos'] as List)) {
        if (p is String) tier[p] = 'main';
      }
    }
    final pin = <String, String>{};
    final rawPin = j['pin'];
    if (rawPin is Map) {
      rawPin.forEach((k, v) {
        if (k is String && v is String) pin[k] = v;
      });
    }
    final p = AnchigiPlayer(
      id: (j['id'] as String?) ?? genPlayerId(),
      name: (j['name'] as String?) ?? '',
      tier: tier,
      here: j['here'] as bool? ?? true,
      leave: j['leave'] as String?,
      pin: pin,
      pinTeam: (j['pinTeam'] as num?)?.toInt(),
      restFirst: j['restFirst'] as bool? ?? false,
      gender: j['g'] is String ? j['g'] as String : null,
      group: j['grp'] is String ? j['grp'] as String : null,
    );
    p.normalize();
    return p;
  }
}

/// 일괄 추가 한 줄 읽기 — '남/홍길동/삼육대 세터 차' 처럼 성별 · 이름 · 소속 · 포지션.
/// '/' 와 띄어쓰기로 끊고, 성별 · 포지션 말이 아닌 첫 낱말이 이름, 둘째가 소속.
/// 포지션은 종목마다 처음 적은 것이 주, 나머지는 가능. (웹과 같음)
/// [tags] 가 꺼져 있으면(추가 기능 '성별 · 소속'을 안 씀) 소속을 가르지 않고
/// 남은 낱말을 모두 이름으로 본다 — '홍 길동' 의 '길동' 이 소속이 되지 않게.
AnchigiPlayer parseBulkLine(
  String line, {
  String sport = 'v6',
  bool tags = true,
}) {
  final p = AnchigiPlayer(id: genPlayerId(), name: '', sport: sport);
  final rest = <String>[];
  for (final w in line.split(RegExp(r'[/\s]+')).where((x) => x.isNotEmpty)) {
    if (const {'남', '남자', 'm', 'M'}.contains(w)) {
      p.gender = 'm';
      continue;
    }
    if (const {'여', '여자', 'f', 'F', 'w', 'W'}.contains(w)) {
      p.gender = 'f';
      continue;
    }
    final keys = kBulkPos[w.toUpperCase()];
    if (keys == null) {
      rest.add(w);
      continue;
    }
    for (final k in keys) {
      if (p.tier[k] != null) continue;
      final seats = kSports.map(posOfSport).firstWhere((l) => l.contains(k));
      p.tier[k] = seats.any((q) => p.tier[q] == 'main') ? 'sub' : 'main';
    }
  }
  if (rest.isEmpty) {
    p.name = line.trim();
  } else if (tags) {
    p.name = rest.first;
    if (rest.length > 1) p.group = rest[1];
  } else {
    p.name = rest.join(' ');
  }
  return p..normalize();
}

/// 누적 기록. 원본 stat[id] = {play, bench, pos:{...}, mates:{...}}.
class AnchigiStat {
  int play;
  int bench;
  Map<String, int> pos;

  /// 같은 팀으로 뛴 경기 수. 상대 id → 횟수. 늘 같은 사람끼리만 묶이지 않게
  /// 솔버가 이 값이 큰 짝을 같은 팀에 두는 걸 꺼린다.
  Map<String, int> mates;

  AnchigiStat({
    this.play = 0,
    this.bench = 0,
    Map<String, int>? pos,
    Map<String, int>? mates,
  }) : pos = pos ?? {for (final p in kAllPos) p: 0},
       mates = mates ?? {} {
    // 6인제만 쓰던 시절의 기록에는 9인제 자리 칸이 없다.
    for (final p in kAllPos) {
      this.pos.putIfAbsent(p, () => 0);
    }
  }

  AnchigiStat copy() => AnchigiStat(
    play: play,
    bench: bench,
    pos: Map<String, int>.from(pos),
    mates: Map<String, int>.from(mates),
  );

  Map<String, dynamic> toJson() => {
    'play': play,
    'bench': bench,
    'pos': pos,
    if (mates.isNotEmpty) 'mates': mates,
  };

  factory AnchigiStat.fromJson(Map<String, dynamic> j) {
    final pos = {for (final p in kAllPos) p: 0};
    final raw = j['pos'];
    if (raw is Map) {
      raw.forEach((k, v) {
        if (k is String && pos.containsKey(k) && v is num) {
          pos[k] = v.toInt();
        }
      });
    }
    final mates = <String, int>{};
    final rawM = j['mates'];
    if (rawM is Map) {
      rawM.forEach((k, v) {
        if (k is String && v is num) mates[k] = v.toInt();
      });
    }
    return AnchigiStat(
      play: (j['play'] as num?)?.toInt() ?? 0,
      bench: (j['bench'] as num?)?.toInt() ?? 0,
      pos: pos,
      mates: mates,
    );
  }
}
