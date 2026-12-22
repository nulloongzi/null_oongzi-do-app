// chip_select.dart — 칩 선택 (단일/다중). 웹 data-val 코드와 동일하게 사용.
// 모양: 검색 조건 시트 = 웹 .chip(10×18·14), 등록·신고 폼 = 웹 .reg-chip(7×13·13) → [dense].
import 'package:flutter/material.dart';
import '../theme.dart';
import 'bounce_tap.dart';
import 'bowl_text.dart';

typedef ChipOption = ({String label, String value});

/// 칩 하나. 켜면 옐로 + 굵은 글자(시트 크기에선 옐로 그림자까지).
class SelectChip extends StatelessWidget {
  final String label;
  final bool selected;
  final ValueChanged<bool> onSelected;
  final bool dense;
  const SelectChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onSelected,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final size = dense ? 13.0 : 14.0;
    return BounceTap(
      child: DecoratedBox(
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          shadows: selected && !dense
              ? const [
                  BoxShadow(
                    color: Color(0x4DFAC710),
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ]
              : null,
        ),
        child: FilterChip(
          label: BowlText(label),
          selected: selected,
          onSelected: onSelected,
          // 손가락 자리를 48px 로 넓히는 투명 여백을 끈다 — 줄 사이가 웹보다 두 배로 벌어졌다.
          materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: dense
              ? const EdgeInsets.symmetric(horizontal: 5, vertical: 7)
              : const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          labelStyle: TextStyle(
            fontFamily: 'Pretendard',
            fontSize: size,
            color: selected ? NurungjiColors.dark : const Color(0xFF5D4037),
            fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
          ),
          shape: const StadiumBorder(),
          showCheckmark: false,
        ),
      ),
    );
  }
}

class SingleChoiceChips extends StatelessWidget {
  final List<ChipOption> options;
  final String? selected;
  final ValueChanged<String> onChanged;
  final bool dense;
  const SingleChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final o in options)
        SelectChip(
          label: o.label,
          selected: o.value == selected,
          onSelected: (_) => onChanged(o.value),
          dense: dense,
        ),
    ],
  );
}

class MultiChoiceChips extends StatelessWidget {
  final List<ChipOption> options;
  final Set<String> selected;
  final ValueChanged<Set<String>> onChanged;
  final bool dense;
  const MultiChoiceChips({
    super.key,
    required this.options,
    required this.selected,
    required this.onChanged,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: [
      for (final o in options)
        SelectChip(
          label: o.label,
          selected: selected.contains(o.value),
          onSelected: (on) {
            final s = Set<String>.of(selected);
            on ? s.add(o.value) : s.remove(o.value);
            onChanged(s);
          },
          dense: dense,
        ),
    ],
  );
}
