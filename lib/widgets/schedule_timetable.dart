// schedule_timetable.dart — 상세시트용 단일 팀 주간 시간표. 웹 club-detail renderTimetables 대응.
// 요일×시간 그리드에 운동 시간 블록 + 오늘 요일 강조. schedule_parse 재사용.
import 'package:flutter/material.dart';
import '../services/i18n.dart';
import '../services/schedule_parse.dart';
import '../theme.dart';

class ScheduleTimetable extends StatelessWidget {
  final List<SchedEvent> events;
  final Color accent;
  const ScheduleTimetable({
    super.key,
    required this.events,
    this.accent = NurungjiColors.yellow,
  });

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const SizedBox.shrink();
    var minH = 24.0, maxH = 0.0;
    for (final e in events) {
      if (e.start < minH) minH = e.start;
      if (e.end > maxH) maxH = e.end;
    }
    final displayStart = (minH.floor() - 1).clamp(6, 22).toInt();
    final displayEnd = (maxH.ceil() + 1).clamp(displayStart + 1, 24).toInt();
    final totalHours = displayEnd - displayStart;
    final rowH = (260.0 / totalHours).clamp(30.0, 54.0).toDouble();
    final contentH = totalHours * rowH;
    final todayIdx = DateTime.now().weekday - 1; // 월=0 .. 일=6

    // 웹 .ft-container 와 같은 표: 베이지 머리 띠 + 갈색 밑줄, 크림 시간 칸, 옅은 노랑 블록.
    return Container(
      margin: const EdgeInsets.only(top: 8, bottom: 4),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      // 테두리는 내용 위에 — 머리 띠·시간 칸 색이 모서리 선을 덮지 않게
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _headerRow(todayIdx),
          SizedBox(
            height: contentH,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _timeCol(displayStart, displayEnd, rowH),
                for (final day in scheduleDays)
                  Expanded(child: _dayCol(day, displayStart, totalHours, rowH)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static const _line = Color(0xFFD7CCC8);
  static const _soft = Color(0xFFEFEBE9);
  static const _timeW = 48.0;

  Widget _headerRow(int todayIdx) => Container(
    height: 35,
    decoration: const BoxDecoration(
      color: _soft,
      border: Border(bottom: BorderSide(color: NurungjiColors.brown, width: 2)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(width: _timeW, color: NurungjiColors.bg),
        for (var i = 0; i < scheduleDays.length; i++)
          Expanded(
            child: Container(
              alignment: Alignment.center,
              color: i == todayIdx ? NurungjiColors.today : null,
              child: Text(
                i18nDay(scheduleDays[i]),
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: i == todayIdx ? FontWeight.w800 : FontWeight.w700,
                  color: i == todayIdx ? Colors.white : NurungjiColors.brown,
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _timeCol(int start, int end, double rowH) => Container(
    width: _timeW,
    decoration: const BoxDecoration(
      color: NurungjiColors.bg,
      border: Border(right: BorderSide(color: _line)),
    ),
    child: Column(
      children: [
        for (int h = start; h < end; h++)
          Container(
            height: rowH,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: _soft)),
            ),
            child: Text(
              getHourLabel(h),
              maxLines: 1,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: NurungjiColors.brown,
              ),
            ),
          ),
      ],
    ),
  );

  Widget _dayCol(String day, int displayStart, int totalHours, double rowH) {
    final dayEvents = events.where((e) => e.day == day).toList();
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(right: BorderSide(color: _soft)),
      ),
      child: Stack(
        children: [
          Column(
            children: [
              for (int i = 0; i < totalHours; i++)
                Container(
                  height: rowH,
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFF5F5F5)),
                    ),
                  ),
                ),
            ],
          ),
          for (final e in dayEvents)
            Positioned(
              top: (e.start - displayStart) * rowH,
              left: 1,
              right: 1,
              height: ((e.end - e.start) * rowH - 1)
                  .clamp(16.0, 9999.0)
                  .toDouble(),
              child: _block(e),
            ),
        ],
      ),
    );
  }

  // 시작 ~ 끝 (길이). 좁은 칸이라 오전/오후와 시각을 두 줄로 나눈다(웹과 같음).
  Widget _block(SchedEvent e) => Container(
    padding: const EdgeInsets.only(left: 1),
    decoration: BoxDecoration(
      color: Color.lerp(Colors.white, accent, 0.24),
      borderRadius: BorderRadius.circular(6),
      border: Border(left: BorderSide(color: accent, width: 3)),
    ),
    alignment: Alignment.center,
    // 짧은 운동은 다 못 들어간다 — 넘치면 줄여 그린다(글자 크기 설정이 커도 안 깨지게)
    child: FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        (e.end - e.start) >= 1.5
            ? '${time12(e.start).replaceAll(' ', '\n')}\n~\n'
                  '${time12(e.end).replaceAll(' ', '\n')}\n(${durLabel(e.end - e.start)})'
            : time12(e.start).replaceAll(' ', '\n'),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 10,
          height: 1.2,
          fontWeight: FontWeight.w700,
          color: Color(0xFF3E2723),
        ),
      ),
    ),
  );
}
