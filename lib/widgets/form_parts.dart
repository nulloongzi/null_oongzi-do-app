// form_parts.dart — 등록·신고·급구·모집 폼이 함께 쓰는 조각.
// 웹 .reg-modal-header / .reg-form-group label / .reg-submit-btn / .rp-intro 와 같은 값이라,
// 폼마다 따로 그리지 않고 여기서만 맞춘다.
import 'package:flutter/material.dart';
import '../theme.dart';
import 'bowl_text.dart';

/// 폼 이름표 — 웹 .reg-form-group label
const formLabelStyle = TextStyle(
  fontFamily: 'Pretendard',
  fontSize: 13,
  fontWeight: FontWeight.w500,
  color: Color(0xFF666666),
);

/// 폼 안 작은 설명 — 웹 .rp-note · .ug-auto-off
const formNoteStyle = TextStyle(
  fontFamily: 'Pretendard',
  fontSize: 12,
  height: 1.5,
  color: NurungjiColors.brown,
);

/// 제목 + 닫기 X + 아래 줄.
class FormHeader extends StatelessWidget {
  final String title;
  final VoidCallback? onClose; // null 이면 지금 화면을 닫는다
  final EdgeInsets padding;
  const FormHeader(
    this.title, {
    super.key,
    this.onClose,
    // 바텀시트는 끄는 손잡이가 위에 있어 위 여백이 없다
    this.padding = const EdgeInsets.fromLTRB(20, 0, 8, 6),
  });

  @override
  Widget build(BuildContext context) => Container(
    padding: padding,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: Color(0x0D000000))),
    ),
    child: Row(
      children: [
        Expanded(
          child: BowlText(
            title,
            style: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: Color(0xFF333333),
            ),
          ),
        ),
        IconButton(
          onPressed: onClose ?? () => Navigator.maybePop(context),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          icon: const Icon(Icons.close, size: 22, color: Color(0xFF888888)),
        ),
      ],
    ),
  );
}

/// 바텀시트 폼 틀: 고정된 머리 + 스크롤 본문. 키보드가 올라오면 그만큼 밀어 올린다.
class FormSheetBody extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const FormSheetBody({super.key, required this.title, required this.children});

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FormHeader(title),
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: children,
            ),
          ),
        ),
      ],
    ),
  );
}

/// 이름표 + 칸.
class FormGroup extends StatelessWidget {
  final String label;
  final Widget child;
  final bool invalid;
  const FormGroup(this.label, this.child, {super.key, this.invalid = false});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 15),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: invalid
              ? formLabelStyle.copyWith(color: NurungjiColors.error)
              : formLabelStyle,
        ),
        const SizedBox(height: 6),
        child,
      ],
    ),
  );
}

/// 노란 줄이 붙은 안내 상자 — 웹 등록 폼의 tip · .reg-login-hint. `**이 사이**` 는 굵게.
class FormTip extends StatelessWidget {
  final String text;
  const FormTip(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
    decoration: const BoxDecoration(
      color: Color(0x1AFFC107), // rgba(255,193,7,.1)
      border: Border(left: BorderSide(color: Color(0xFFFFC107), width: 3)),
      borderRadius: BorderRadius.all(Radius.circular(4)),
    ),
    child: Text.rich(
      TextSpan(
        children: [
          for (final (i, s) in text.split('**').indexed)
            TextSpan(
              text: s,
              style: i.isOdd
                  ? const TextStyle(fontWeight: FontWeight.w700)
                  : null,
            ),
        ],
      ),
      style: const TextStyle(
        color: Color(0xFF555555),
        fontSize: 13,
        height: 1.4,
      ),
    ),
  );
}

/// 폼 맨 아래 큰 버튼 모양.
final formSubmitStyle = ElevatedButton.styleFrom(
  backgroundColor: NurungjiColors.brown,
  foregroundColor: Colors.white,
  disabledBackgroundColor: NurungjiColors.brown.withValues(alpha: 0.6),
  disabledForegroundColor: Colors.white,
  minimumSize: const Size(double.infinity, 50),
  shape: RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(NurungjiRadius.input),
  ),
  textStyle: const TextStyle(
    fontFamily: 'Pretendard',
    fontSize: 16,
    fontWeight: FontWeight.w600,
  ),
);

/// 보내는 중 표시(기본은 갈색 버튼 위라 흰색).
class FormSubmitSpinner extends StatelessWidget {
  const FormSubmitSpinner({super.key, this.color = Colors.white});

  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: 20,
    height: 20,
    child: CircularProgressIndicator(strokeWidth: 2, color: color),
  );
}
