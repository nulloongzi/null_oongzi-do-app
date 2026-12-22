// pickup_chip.dart — 픽업 종목·레벨·환영 칩(웹 .pl-chip). 목록과 상세가 같이 쓴다.
import 'package:flutter/material.dart';

class PickupChip extends StatelessWidget {
  final String text;
  final Color bg;
  final Color fg;
  const PickupChip(this.text, {super.key})
    : bg = const Color(0xFFF2F0E8),
      fg = const Color(0xFF6D6258);
  const PickupChip.sport(this.text, {super.key})
    : bg = const Color(0xFFE3F2FD),
      fg = const Color(0xFF1565C0);
  const PickupChip.beginner(this.text, {super.key})
    : bg = const Color(0xFFE8F5E9),
      fg = const Color(0xFF2E7D32);
  const PickupChip.english(this.text, {super.key})
    : bg = const Color(0xFFE8EEFC),
      fg = const Color(0xFF2B50AA);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(8),
    ),
    child: Text(
      text,
      style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 11),
    ),
  );
}
