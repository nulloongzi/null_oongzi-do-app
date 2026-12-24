// week_day_chip.dart — 요일 칩(웹 .wk-day). 내 일정 시트와 내 장소 지도가 함께 쓴다.
import 'package:flutter/material.dart';

import '../services/i18n.dart';
import '../theme.dart';
import 'bounce_tap.dart';

class WeekDayChip extends StatelessWidget {
  final String day; // 월~일
  final String? label; // 요일 대신 쓸 글('평일')
  final bool on;
  final int? count; // 그날 갈 수 있는 곳 수
  final VoidCallback? onTap; // null 이면 고를 수 없는 날
  const WeekDayChip({
    super.key,
    required this.day,
    this.label,
    required this.on,
    this.count,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final color = on
        ? NurungjiColors.dark
        : NurungjiColors.chipFg.withValues(alpha: onTap == null ? 0.55 : 1);
    return Semantics(
      button: true,
      enabled: onTap != null,
      selected: on,
      child: BounceTap(
        onTap: onTap,
        child: Container(
          height: 44,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: on
                ? NurungjiColors.yellow
                : onTap == null
                ? null
                : NurungjiColors.chipBg,
            borderRadius: BorderRadius.circular(14),
          ),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              children: [
                Text(
                  label ?? i18nDay(day),
                  style: TextStyle(
                    fontSize: 14,
                    height: 1.2,
                    fontWeight: on
                        ? FontWeight.w800
                        : onTap == null
                        ? FontWeight.w500
                        : FontWeight.w700,
                    color: color,
                  ),
                ),
                if (count != null)
                  Text(
                    '$count',
                    style: TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
