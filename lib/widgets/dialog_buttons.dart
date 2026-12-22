// dialog_buttons.dart — 팝업(AlertDialog) 아래 버튼 줄. 웹 js/dialog.js .nz-btn 과 같은 모양:
// 같은 너비로 나란히 놓인 채운 버튼. 물러나기=베이지, 하기=옐로, 되돌릴 수 없는 일=진한 주황.
import 'package:flutter/material.dart';
import '../theme.dart';

class DialogBtn extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool autofocus;
  final Color bg;
  final Color fg;

  /// 물러나기(취소 · 나중에)
  const DialogBtn.ghost(
    this.label, {
    super.key,
    required this.onPressed,
    this.autofocus = false,
  }) : bg = NurungjiColors.chipBg,
       fg = NurungjiColors.chipFg;

  /// 하기
  const DialogBtn.primary(
    this.label, {
    super.key,
    required this.onPressed,
    this.autofocus = false,
  }) : bg = NurungjiColors.yellow,
       fg = NurungjiColors.dark;

  /// 되돌릴 수 없는 일(지우기 · 탈퇴)
  const DialogBtn.danger(
    this.label, {
    super.key,
    required this.onPressed,
    this.autofocus = false,
  }) : bg = NurungjiColors.urgentInk,
       fg = Colors.white;

  @override
  Widget build(BuildContext context) => TextButton(
    onPressed: onPressed,
    autofocus: autofocus,
    style: TextButton.styleFrom(
      backgroundColor: bg,
      foregroundColor: fg,
      disabledBackgroundColor: bg.withValues(alpha: 0.5),
      disabledForegroundColor: fg.withValues(alpha: 0.6),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NurungjiRadius.button),
      ),
      textStyle: const TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 14,
        fontWeight: FontWeight.w800,
      ),
    ),
    child: Text(label, textAlign: TextAlign.center),
  );
}

/// [AlertDialog.actions] 에 그대로 넣는다. 버튼들이 폭을 똑같이 나눠 갖는다.
List<Widget> dialogButtons(List<Widget> buttons) => [
  SizedBox(
    width: double.maxFinite,
    child: Row(
      children: [
        for (final (i, b) in buttons.indexed) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(child: b),
        ],
      ],
    ),
  ),
];
