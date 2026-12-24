// pick_menu.dart — 누르면 고를 것이 펼쳐지는 칸. 내 장소 지도와 내 일정이 함께 쓴다.
import 'package:flutter/material.dart';

import '../theme.dart';

/// 누르면 고를 것이 펼쳐진다(웹 select). 모양은 [child] 가 그린다.
class PickMenu<T> extends StatelessWidget {
  final String label; // 화면 읽기용
  final T value;
  final Map<T, String> options;
  final ValueChanged<T> onChanged;
  final Widget Function(String text) child;
  const PickMenu({
    super.key,
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    required this.child,
  });

  // PopupMenu 는 null 값을 '취소'로 여겨서 순서 번호로 주고받는다
  @override
  Widget build(BuildContext context) {
    final keys = options.keys.toList();
    return PopupMenuButton<int>(
      tooltip: label,
      initialValue: keys.contains(value) ? keys.indexOf(value) : null,
      position: PopupMenuPosition.under,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NurungjiRadius.dialog),
      ),
      onSelected: (i) => onChanged(keys[i]),
      itemBuilder: (_) => [
        for (final (i, k) in keys.indexed)
          PopupMenuItem(
            value: i,
            child: Text(
              options[k]!,
              style: TextStyle(
                fontFamily: 'Pretendard',
                fontSize: 14,
                fontWeight: k == value ? FontWeight.w800 : FontWeight.w500,
                color: NurungjiColors.dark,
              ),
            ),
          ),
      ],
      child: child(options[value] ?? ''),
    );
  }
}
