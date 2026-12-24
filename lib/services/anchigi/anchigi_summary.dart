// anchigi_summary.dart — '이미지로 저장' 누적표 계산. 웹 js/anchigi-image.js summarize · teamSize 와 같은 식
// (웹 tests/anchigi-image.test.js ↔ 앱 test/anchigi/anchigi_image_test.dart 가 같은 예로 본다).
import 'dart:math' as math;

import '../../models/anchigi/anchigi_round.dart';

/// 그림에 담을 라운드 하나(확정한 것이든 지금 뽑아 둔 것이든).
typedef ImageRound = ({int round, List<GameResult> games, String sport});

/// 대기한 경기의 칸 값. 뛴 경기는 자리 키, 없었던 경기는 빈 문자열.
const String kRestCell = 'rest';

class SummaryRow {
  final String id;
  final String name;
  final List<String> cells;

  /// 처음 온 경기 칸 번호.
  final int from;
  final int play;
  final int bench;

  /// 자리 키 → 뛴 횟수(처음 선 순서).
  final Map<String, int> pos;

  const SummaryRow({
    required this.id,
    required this.name,
    required this.cells,
    required this.from,
    required this.play,
    required this.bench,
    required this.pos,
  });
}

class AnchigiSummary {
  /// 경기 칸(라운드 · 라운드 안 순번).
  final List<({int round, int game})> cols;
  final List<SummaryRow> rows;

  /// 두 경기 넘게 이어서 쉰 적 있는 사람 수.
  final int restTwice;

  /// 한 번이라도 한 팀이 된 짝 / 가능한 짝 / 가장 많이 만난 횟수 / 그런 짝 수.
  final ({int made, int all, int top, int topPairs}) pairs;

  const AnchigiSummary({
    required this.cols,
    required this.rows,
    required this.restTwice,
    required this.pairs,
  });
}

AnchigiSummary summarizeRounds(
  List<ImageRound> rounds,
  List<PlayerRef> players,
) {
  // 명단 순서를 먼저 잡고, 지운 사람은 기록에 남은 이름으로 뒤에 붙인다.
  final names = <String, String>{for (final p in players) p.id: p.name};
  final n = rounds.fold(0, (a, r) => a + r.games.length);
  final cells = <String, List<String>>{};
  final mates = <String, int>{};
  final cols = <({int round, int game})>[];

  void put(String id, String name, String v) {
    names.putIfAbsent(id, () => name);
    cells.putIfAbsent(id, () => List.filled(n, ''))[cols.length - 1] = v;
  }

  for (final r in rounds) {
    for (var gi = 0; gi < r.games.length; gi++) {
      cols.add((round: r.round, game: gi + 1));
      final g = r.games[gi];
      for (final team in g.teams) {
        final on = team.where((x) => !x.empty).toList();
        for (var i = 0; i < on.length; i++) {
          put(on[i].id, on[i].name, on[i].pos);
          for (final y in on.skip(i + 1)) {
            final k = on[i].id.compareTo(y.id) < 0
                ? '${on[i].id}|${y.id}'
                : '${y.id}|${on[i].id}';
            mates[k] = (mates[k] ?? 0) + 1;
          }
        }
      }
      for (final b in g.bench) {
        put(b.id, b.name, kRestCell);
      }
    }
  }

  final rows = <SummaryRow>[];
  var restTwice = 0;
  for (final e in names.entries) {
    final c = cells[e.key];
    if (c == null) continue; // 한 번도 안 온 사람은 표에서 뺀다
    var bench = 0, play = 0, streak = 0, longest = 0;
    final pos = <String, int>{};
    for (final v in c) {
      streak = v == kRestCell ? streak + 1 : 0;
      longest = math.max(longest, streak);
      if (v == kRestCell) {
        bench++;
      } else if (v.isNotEmpty) {
        play++;
        pos[v] = (pos[v] ?? 0) + 1;
      }
    }
    if (longest >= 2) restTwice++;
    rows.add(
      SummaryRow(
        id: e.key,
        name: e.value,
        cells: c,
        from: c.indexWhere((v) => v.isNotEmpty),
        play: play,
        bench: bench,
        pos: pos,
      ),
    );
  }
  final top = mates.values.fold(0, math.max);
  return AnchigiSummary(
    cols: cols,
    rows: rows,
    restTwice: restTwice,
    pairs: (
      made: mates.length,
      all: rows.length * (rows.length - 1) ~/ 2,
      top: top,
      topPairs: mates.values.where((v) => v == top).length,
    ),
  );
}

/// 모든 경기에서 두 팀 인원이 같으면 그 수, 아니면 0.
int commonTeamSize(List<ImageRound> rounds) {
  final sizes = {
    for (final r in rounds)
      for (final g in r.games)
        for (final t in g.teams) t.where((x) => !x.empty).length,
  };
  return sizes.length == 1 ? sizes.first : 0;
}
