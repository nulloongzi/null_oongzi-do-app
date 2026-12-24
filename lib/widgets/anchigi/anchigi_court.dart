// anchigi_court.dart — 한 경기의 코트 시각화. 원본 anchigi.html의 toZones/sideHTML 포팅.
// 두 팀이 네트를 사이에 두고 마주 보도록 아래 팀은 자리 배열을 뒤집는다.
// 6인제는 로테이션이 있어 존(1~6)으로 서고, 9인제는 로테이션이 없어
// 속공 수에 따른 포메이션의 줄 인원(2-4-3 · 3-4-2 · 4-3-2)대로 선다.
import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../models/anchigi/anchigi_constants.dart';
import '../../models/anchigi/anchigi_round.dart';
import '../../services/i18n.dart';
import '../../theme.dart';
import 'anchigi_colors.dart';
import 'anchigi_common.dart';

/// 위 팀: 후위 1·6·5 / 전위 2·3·4. 아래 팀은 마주 보도록 좌우·앞뒤가 뒤집힌다.
const List<List<int>> _topRows = [
  [1, 6, 5],
  [2, 3, 4],
];
const List<List<int>> _botRows = [
  [4, 3, 2],
  [5, 6, 1],
];

/// 코트 한 칸. 비어 있으면 [pl] 이 null, 사람이 없어 비운 자리면 pl.empty.
typedef CourtCell = ({String label, SlotAssign? pl});

/// 존 번호 → 배치된 사람. 존을 안 싣던 시절의 기록용 폴백.
/// 센터 2 + 리베로 1(7인)이면 리베로는 코트 밖이라 존을 차지하지 않는다 —
/// 그냥 6번에 넣으면 후위 센터를 덮어써 한 명이 사라진다.
({Map<int, SlotAssign> zones, SlotAssign? off}) _legacyZones(
  List<SlotAssign> lineup,
) {
  final z = <int, SlotAssign>{};
  final ohs = [2, 5], mbs = [3, 6];
  SlotAssign? off;
  final split =
      lineup.where((x) => x.pos == 'MB').length == 2 &&
      lineup.where((x) => x.pos == 'Li').length == 1;
  for (final p in lineup) {
    switch (p.pos) {
      case 'S':
        z[1] = p;
      case 'OP':
        z[4] = p;
      case 'OH':
        if (ohs.isNotEmpty) z[ohs.removeAt(0)] = p;
      case 'MB':
        if (mbs.isNotEmpty) z[mbs.removeAt(0)] = p;
      case 'Li':
        if (split) {
          off = p;
        } else {
          z[6] = p;
        }
    }
  }
  return (zones: z, off: off);
}

/// 코트 칸 머리에 붙는 작은 글씨 — 자리 이름이 있으면 그걸, 없으면 존 번호.
String anchigiSeatLabel(SlotAssign x) {
  if (x.label.isNotEmpty && x.zone != 0) {
    return '${t('ag_court_zone_short')}${x.zone} · ${t(x.label)}';
  }
  if (x.label.isNotEmpty) return t(x.label);
  if (x.zone != 0) return '${t('ag_court_zone_short')}${x.zone}';
  return t('ag_posx_${x.pos}');
}

/// 한 팀의 코트 칸을 줄 단위로 만든다(화면과 저장 그림이 같이 쓴다).
/// 6인제는 존(1~6)으로 두 줄, 9인제는 포메이션의 줄 인원대로 세 줄.
({List<List<CourtCell>> rows, List<SlotAssign> off}) anchigiCourtRows(
  GameResult game,
  int teamIdx, {
  required bool top,
  required String sport,
}) {
  final lineup = game.teams[teamIdx];
  final off = lineup.where((x) => x.off).toList();
  final on = lineup.where((x) => !x.off).toList();

  if (sport == 'v9') {
    final ids = game.tpls;
    final tpl = ids == null || teamIdx >= ids.length
        ? null
        : templateById(ids[teamIdx]);
    final lens = (tpl?.rows != null && tpl!.slots.length == lineup.length)
        ? tpl.rows!
        : [for (var i = 0; i < on.length; i += 3) 3];
    var rows = <List<CourtCell>>[];
    var i = 0;
    for (final n in lens) {
      final take = on.skip(i).take(n).toList();
      if (take.isEmpty) break;
      rows.add([for (final x in take) (label: anchigiSeatLabel(x), pl: x)]);
      i += n;
    }
    // 위쪽 팀은 네트가 아래라 뒷줄부터 그리고, 좌우도 뒤집힌다.
    if (top) {
      rows = rows.reversed.map((r) => r.reversed.toList()).toList();
    }
    return (rows: rows, off: off);
  }

  var byZone = <int, SlotAssign>{
    for (final x in on)
      if (x.zone != 0) x.zone: x,
  };
  var offAll = off;
  if (byZone.isEmpty) {
    // 존을 안 싣던 시절의 기록.
    final legacy = _legacyZones(on);
    byZone = legacy.zones;
    if (legacy.off != null) offAll = [...off, legacy.off!];
  }
  final order = top ? _topRows : _botRows;
  return (
    rows: [
      for (final row in order)
        [
          for (final zn in row)
            (
              label: byZone[zn] == null
                  ? '${t('ag_court_zone_short')}$zn'
                  : anchigiSeatLabel(byZone[zn]!),
              pl: byZone[zn],
            ),
        ],
    ],
    off: offAll,
  );
}

class AnchigiCourt extends StatelessWidget {
  final GameResult game;

  /// 이 경기의 두 팀 코어 명단(차출 표시용). 자유 편성이면 null.
  final List<List<PlayerRef>>? teamCores;

  final String? picked;
  final ValueChanged<String>? onPick;

  /// 사람 바꾸는 중이면 자리를 눌렀을 때 부른다(빈자리 포함). 아니면 null.
  final ValueChanged<SeatRef>? onSeat;

  /// 바꾸려고 먼저 고른 자리.
  final SeatRef? seat;

  /// 이 경기를 뽑았을 때의 종목.
  final String sport;

  const AnchigiCourt({
    super.key,
    required this.game,
    this.teamCores,
    this.picked,
    this.onPick,
    this.onSeat,
    this.seat,
    this.sport = 'v6',
  });

  bool _isBorrowed(int teamIdx, String id) {
    final cores = teamCores;
    if (cores == null) return false;
    return !cores[teamIdx].any((x) => x.id == id);
  }

  @override
  Widget build(BuildContext context) => AgFrame(
    child: ColoredBox(
      color: NurungjiColors.light,
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          children: [
            _teamLine(0),
            const SizedBox(height: 7),
            _side(context, 0, true),
            // 네트.
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 4, 0, 10),
              child: Row(
                children: [
                  for (var i = 0; i < 30; i++)
                    Expanded(
                      child: Container(
                        height: 2,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        color: NurungjiColors.dark,
                      ),
                    ),
                ],
              ),
            ),
            _side(context, 1, false),
            const SizedBox(height: 1),
            _teamLine(1),
          ],
        ),
      ),
    ),
  );

  /// 팀 이름과 인원. 그림처럼 위 팀은 맨 위, 아래 팀은 맨 아래.
  Widget _teamLine(int teamIdx) {
    final name = teamIdx < game.names.length ? game.names[teamIdx] : '?';
    // 비운 자리는 인원으로 세지 않는다.
    final filled = game.teams[teamIdx].where((x) => !x.empty).length;
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
          decoration: BoxDecoration(
            color: NurungjiColors.dark,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            '${t('ag_team_word')} $name',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
        ),
        Text(
          '$filled${t('ag_people')}',
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: NurungjiColors.brown,
          ),
        ),
      ],
    );
  }

  /// 자리 칸 높이. 휴대폰 글자를 키우면 칸도 같이 커져 아래가 잘리지 않는다.
  double _cellHeight(BuildContext context) =>
      max(58, MediaQuery.textScalerOf(context).scale(58));

  Widget _side(BuildContext context, int teamIdx, bool top) {
    final height = _cellHeight(context);
    final l = anchigiCourtRows(game, teamIdx, top: top, sport: sport);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final row in l.rows)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                for (var i = 0; i < row.length; i++) ...[
                  Expanded(
                    child: _cell(teamIdx, row[i].label, row[i].pl, height),
                  ),
                  if (i != row.length - 1) const SizedBox(width: 6),
                ],
              ],
            ),
          ),
        // 코트 밖에서 교대하는 자리(6인제 리베로).
        for (final o in l.off)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Row(
              children: [
                Flexible(child: _cell(teamIdx, anchigiSeatLabel(o), o, height)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    t('ag_team_swap'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: NurungjiColors.brown,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _cell(int teamIdx, String label, SlotAssign? pl, double height) {
    if (pl == null) {
      return Container(
        height: height,
        decoration: BoxDecoration(
          color: NurungjiColors.chipBg.withValues(alpha: .5),
          borderRadius: BorderRadius.circular(10),
        ),
      );
    }
    final color = agPosColor(pl.pos);
    final ref = (team: teamIdx, index: game.teams[teamIdx].indexOf(pl));
    final sel = onSeat != null && seat == ref;

    // 사람이 없어 비운 자리 — 어떤 자리를 구해야 하는지 여기서 읽힌다.
    if (pl.empty) {
      return GestureDetector(
        onTap: onSeat == null ? null : () => onSeat!(ref),
        child: Container(
          height: height,
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
          decoration: BoxDecoration(
            color: sel
                ? NurungjiColors.yellow.withValues(alpha: .55)
                : NurungjiColors.urgent.withValues(alpha: .06),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: sel
                  ? NurungjiColors.yellow
                  : NurungjiColors.urgent.withValues(alpha: .55),
              width: sel ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 10,
                  height: 1.1, // 10 으로 키운 만큼 줄 간격을 줄여 칸 높이를 지킨다
                  fontWeight: FontWeight.w700,
                  color: NurungjiColors.brown,
                ),
              ),
              Text(
                '(${t('ag_need_label')})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: NurungjiColors.urgentInk, // 흰 바탕 글자는 urgent-ink(대비)
                ),
              ),
              _posBadge(pl.pos, color),
            ],
          ),
        ),
      );
    }

    final hl = onSeat == null ? picked != null && picked == pl.id : sel;
    final borrowed = _isBorrowed(teamIdx, pl.id);

    return GestureDetector(
      onTap: onSeat != null
          ? () => onSeat!(ref)
          : onPick == null
          ? null
          : () => onPick!(pl.id),
      child: Container(
        height: height,
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
        decoration: BoxDecoration(
          color: hl
              ? NurungjiColors.yellow.withValues(alpha: .55)
              : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: hl ? NurungjiColors.yellow : const Color(0x22000000),
            width: hl ? 2 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.center,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 10,
                height: 1.1, // 10 으로 키운 만큼 줄 간격을 줄여 칸 높이를 지킨다
                fontWeight: FontWeight.w700,
                color: NurungjiColors.brown,
              ),
            ),
            Text(
              pl.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: NurungjiColors.dark,
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _posBadge(pl.pos, color),
                if (borrowed) ...[
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(
                      t('ag_borrowed'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 10,
                        height: 1.1,
                        fontWeight: FontWeight.w700,
                        color:
                            NurungjiColors.urgentInk, // 흰 바탕 글자는 urgent-ink(대비)
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _posBadge(String pos, AgPosColor color) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(
      color: color.fill,
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      t('ag_posx_$pos'),
      style: TextStyle(
        fontSize: 10,
        height: 1.1,
        fontWeight: FontWeight.w900,
        color: color.onFill,
      ),
    ),
  );
}

/// 간단히 보기 — 코트 그림 대신 '자리 · 사람' 한 줄.
class AnchigiLineupList extends StatelessWidget {
  final GameResult game;
  final List<List<PlayerRef>>? teamCores;
  final String? picked;
  final ValueChanged<String>? onPick;

  /// 사람 바꾸는 중이면 자리를 눌렀을 때 부른다(빈자리 포함). 아니면 null.
  final ValueChanged<SeatRef>? onSeat;

  /// 바꾸려고 먼저 고른 자리.
  final SeatRef? seat;

  const AnchigiLineupList({
    super.key,
    required this.game,
    this.teamCores,
    this.picked,
    this.onPick,
    this.onSeat,
    this.seat,
  });

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var ti = 0; ti < game.teams.length; ti++)
        Padding(
          padding: const EdgeInsets.only(bottom: 7),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x22000000)),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: NurungjiColors.dark,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    '${t('ag_team_word')} ${ti < game.names.length ? game.names[ti] : '?'}',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
                for (var i = 0; i < game.teams[ti].length; i++)
                  _slot((team: ti, index: i), game.teams[ti][i]),
              ],
            ),
          ),
        ),
    ],
  );

  Widget _slot(SeatRef ref, SlotAssign pl) {
    final ti = ref.team;
    final sel = onSeat != null && seat == ref;
    final label = pl.label.isNotEmpty ? t(pl.label) : t('ag_posx_${pl.pos}');
    if (pl.empty) {
      return GestureDetector(
        onTap: onSeat == null ? null : () => onSeat!(ref),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: onSeat == null ? 0 : 6,
            vertical: onSeat == null ? 0 : 2,
          ),
          decoration: BoxDecoration(
            color: sel ? NurungjiColors.yellow : Colors.transparent,
            borderRadius: BorderRadius.circular(7),
          ),
          child: Text(
            '$label (${t('ag_need_label')})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              // 흰 바탕 글자는 urgent-ink(대비)
              color: sel ? NurungjiColors.dark : NurungjiColors.urgentInk,
            ),
          ),
        ),
      );
    }
    final borrowed =
        teamCores != null && !teamCores![ti].any((x) => x.id == pl.id);
    final hl = onSeat == null ? picked != null && picked == pl.id : sel;
    return GestureDetector(
      onTap: onSeat != null
          ? () => onSeat!(ref)
          : onPick == null
          ? null
          : () => onPick!(pl.id),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(
          color: hl ? NurungjiColors.yellow : Colors.transparent,
          borderRadius: BorderRadius.circular(7),
        ),
        child: Text(
          '$label · ${pl.name}${borrowed ? ' (${t('ag_borrowed')})' : ''}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: NurungjiColors.dark,
          ),
        ),
      ),
    );
  }
}
