// diet_grid.dart — 식단표(찜한 팀 주간 시간표). 웹 renderCombinedSchedule 포팅.
// 요일×시간 그리드에 세 겹: 내 일정(회색) · 담은 팀과 직접 추가한 운동(칸 색) · 갈 수 있는 곳의 수(연한 점선 칸).
import 'dart:math' as math;

import 'package:flutter/material.dart';
import '../services/i18n.dart';
import '../services/my_week.dart' show PlaceDay;
import '../services/schedule_parse.dart';
import '../theme.dart';
import 'dashed_border.dart';

class DietTeam {
  final String name;
  final bool isCustom;
  final int slotIdx; // 0~4 (색)
  final List<SchedEvent> events;
  DietTeam({
    required this.name,
    required this.isCustom,
    required this.slotIdx,
    required this.events,
  });
}

/// 누를 수 있는 바탕 칸. [count] 가 있으면 추천(갈 수 있는 곳의 수), 없으면 내 일정(장소 그림).
class DietBlock {
  final SchedEvent at;
  final int? count;
  final IconData? icon;
  final String label; // 화면 읽기용
  final VoidCallback onTap;
  const DietBlock({
    required this.at,
    this.count,
    this.icon,
    required this.label,
    required this.onTap,
  });
}

class DietGrid extends StatelessWidget {
  final List<DietTeam> teams;
  final List<DietBlock> blocks;
  final List<PlaceDay>? week; // 열의 요일과 날짜. 없으면 월~일
  const DietGrid({
    super.key,
    required this.teams,
    this.blocks = const [],
    this.week,
  });

  List<String> get _days => [
    if (week case final w?) ...w.map((x) => x.day) else ...scheduleDays,
  ];

  static const _slotBg = [
    Color(0xFFFFFDE7),
    Color(0xFFFFF3E0),
    Color(0xFFF1F8E9),
    Color(0xFFFBE9E7),
    Color(0xFFF3E5F5),
  ];
  static const _slotBorder = [
    Color(0xFFFBC02D),
    Color(0xFFF57C00),
    Color(0xFF689F38),
    Color(0xFFD84315),
    Color(0xFF8E24AA),
  ];

  @override
  Widget build(BuildContext context) {
    final all = <({SchedEvent e, DietTeam t})>[];
    for (final t in teams) {
      for (final e in t.events) {
        all.add((e: e, t: t));
      }
    }
    if (all.isEmpty && blocks.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Center(
          child: Text(
            t('lb_no_sched'),
            style: const TextStyle(color: NurungjiColors.brown),
          ),
        ),
      );
    }

    var minH = 24.0, maxH = 0.0;
    for (final e in [for (final x in all) x.e, for (final b in blocks) b.at]) {
      if (e.start < minH) minH = e.start;
      if (e.end > maxH) maxH = e.end;
    }
    final displayStart = (minH.floor() - 1).clamp(6, 22).toInt();
    final displayEnd = (maxH.ceil() + 1).clamp(displayStart + 1, 24).toInt();
    final totalHours = displayEnd - displayStart;
    // 내 일정이 깔리면 하루가 길다. 아침부터 밤까지 한눈에
    final hasMine = blocks.any((b) => b.count == null);
    final rowH = (320.0 / totalHours).clamp(hasMine ? 20.0 : 34.0, 70.0);
    final contentH = totalHours * rowH;

    // 웹 .diet-plan-container: 흰 카드 + 베이지 머리 띠 + 갈색 밑줄
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: const Color(0xE6FFFFFF),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _headerRow(),
          SizedBox(
            height: contentH,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _timeCol(displayStart, displayEnd, rowH),
                for (final day in _days)
                  Expanded(
                    child: _dayCol(day, all, displayStart, totalHours, rowH),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerRow() {
    return Container(
      height: week == null ? 30 : 38,
      decoration: const BoxDecoration(
        color: Color(0xFFD7CCC8),
        border: Border(
          bottom: BorderSide(color: NurungjiColors.brown, width: 2),
        ),
      ),
      child: Row(
        children: [
          const SizedBox(width: 40),
          for (final (i, d) in _days.indexed)
            Expanded(
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      i18nDay(d),
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 12,
                        color: NurungjiColors.dark,
                      ),
                    ),
                    if (week?[i].date case final at?)
                      Text(
                        '${at.month}/${at.day}',
                        style: const TextStyle(
                          fontSize: 10,
                          height: 1.1,
                          color: NurungjiColors.dark,
                        ),
                      ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _timeCol(int start, int end, double rowH) {
    return Container(
      width: 40,
      color: NurungjiColors.bg,
      child: Column(
        children: [
          for (int h = start; h < end; h++)
            SizedBox(
              height: rowH,
              width: 40,
              child: Text(
                getHourLabel(h),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: NurungjiColors.brown,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _dayCol(
    String day,
    List<({SchedEvent e, DietTeam t})> all,
    int displayStart,
    int totalHours,
    double rowH,
  ) {
    final dayEvents = all.where((x) => x.e.day == day).toList()
      ..sort((a, b) => a.e.start.compareTo(b.e.start));

    // 겹치는 일정은 칸을 레인으로 쪼개 나란히 놓는다(assignLanes). 예전엔 6px씩
    // 들여쓰고 겹쳐 그려서 나중 블록이 앞 블록을 덮었고, 3개를 넘으면
    // 들여쓰기가 0으로 돌아가 앞의 것들을 완전히 가렸다.
    final lanes = assignLanes([for (final x in dayEvents) x.e]);

    return Container(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: Color(0x11000000))),
      ),
      child: LayoutBuilder(
        builder: (context, c) => Stack(
          children: [
            // 가로 시간선
            Column(
              children: [
                for (int i = 0; i < totalHours; i++)
                  Container(
                    height: rowH,
                    decoration: const BoxDecoration(
                      border: Border(top: BorderSide(color: Color(0x0D000000))),
                    ),
                  ),
              ],
            ),
            // 내 일정과 추천은 바탕에, 담은 팀은 그 위에
            for (final b in blocks)
              if (b.at.day == day)
                ?_backBlock(b, displayStart, displayStart + totalHours, rowH),
            // 이벤트 블록
            for (var i = 0; i < dayEvents.length; i++)
              _eventBlock(
                dayEvents,
                i,
                displayStart,
                totalHours,
                rowH,
                lanes[i],
                c.maxWidth,
              ),
          ],
        ),
      ),
    );
  }

  // 보이는 시간 안으로 잘라 놓는다. 모두 밖이면 그리지 않는다
  ({double top, double height})? _span(
    SchedEvent e,
    int from,
    int to,
    double rowH,
  ) {
    final (start, end) = (math.max(e.start, from), math.min(e.end, to));
    if (end <= start) return null;
    return (
      top: (start - from) * rowH,
      height: math.max((end - start) * rowH - 2, 18),
    );
  }

  Widget? _backBlock(DietBlock b, int from, int to, double rowH) {
    final at = _span(b.at, from, to, rowH);
    if (at == null) return null;
    final radius = BorderRadius.circular(6);
    return Positioned(
      top: at.top,
      left: 1,
      right: 1,
      height: at.height,
      child: Semantics(
        button: true,
        label: b.label,
        excludeSemantics: true,
        child: GestureDetector(
          onTap: b.onTap,
          child: b.count == null
              ? DecoratedBox(
                  decoration: BoxDecoration(
                    color: const Color(0xFFECE7E4),
                    borderRadius: radius,
                  ),
                  child: b.icon == null
                      ? null
                      : Icon(b.icon, size: 15, color: NurungjiColors.brown),
                )
              : DashedBorder(
                  radius: 6,
                  color: NurungjiColors.yellow,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: NurungjiColors.light,
                      borderRadius: radius,
                    ),
                    child: Text(
                      '${b.count}',
                      style: const TextStyle(
                        fontSize: 15,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: NurungjiColors.dark,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }

  Widget _eventBlock(
    List<({SchedEvent e, DietTeam t})> dayEvents,
    int i,
    int displayStart,
    int totalHours,
    double rowH,
    ({int lane, int lanes}) pos,
    double colW,
  ) {
    final evt = dayEvents[i].e;
    final team = dayEvents[i].t;

    final at = _span(evt, displayStart, displayStart + totalHours, rowH);
    if (at == null) return const SizedBox.shrink();
    final slot = team.slotIdx % 5;
    final laneW = (colW - 2) / pos.lanes;

    return Positioned(
      top: at.top,
      left: 1 + laneW * pos.lane,
      width: laneW - (pos.lanes > 1 ? 1 : 0),
      height: at.height,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 2),
        decoration: BoxDecoration(
          color: _slotBg[slot],
          borderRadius: BorderRadius.circular(4),
          border: Border(left: BorderSide(color: _slotBorder[slot], width: 3)),
        ),
        child: Text(
          team.isCustom ? '🍙${team.name}' : team.name,
          style: const TextStyle(
            fontSize: 10,
            height: 1.1,
            color: NurungjiColors.dark,
          ),
          maxLines: (at.height ~/ 12).clamp(1, 6).toInt(),
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
