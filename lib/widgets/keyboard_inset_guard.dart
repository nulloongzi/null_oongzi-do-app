// keyboard_inset_guard.dart — 자판이 없는데 자판 자리만 비어 있는 화면을 막는다.
// 안드로이드에서 자판이 내려간 뒤에도 자판 높이(viewInsets.bottom)가 0 으로 돌아오지 않을 때가 있다.
// 그러면 시트가 그만큼을 계속 비워 폼이 화면 중간에서 잘린다(2026-12-22 팀 등록 시트).
// 글을 쓰는 칸이 없으면 자판도 없으므로, 그때 남은 높이는 0 으로 본다.
import 'dart:math' as math;
import 'package:flutter/material.dart';

/// MaterialApp.builder 에서 앱 전체를 감싼다. 시트·팝업·화면이 모두 고친 값을 받는다.
class KeyboardInsetGuard extends StatefulWidget {
  final Widget child;
  const KeyboardInsetGuard({super.key, required this.child});

  @override
  State<KeyboardInsetGuard> createState() => _KeyboardInsetGuardState();
}

class _KeyboardInsetGuardState extends State<KeyboardInsetGuard> {
  bool _typing = false;

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addListener(_onFocus);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_onFocus);
    super.dispose();
  }

  void _onFocus() {
    final typing =
        FocusManager.instance.primaryFocus?.context
            ?.findAncestorWidgetOfExactType<EditableText>() !=
        null;
    if (typing != _typing) setState(() => _typing = typing);
  }

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final stale = !_typing && mq.viewInsets.bottom > 0;
    return MediaQuery(
      data: stale
          ? mq.copyWith(
              viewInsets: mq.viewInsets.copyWith(bottom: 0),
              // 자판이 덮던 아래쪽 안전 여백(내비게이션 바)도 되돌린다
              padding: mq.padding.copyWith(
                bottom: math.max(mq.padding.bottom, mq.viewPadding.bottom),
              ),
            )
          : mq,
      child: widget.child,
    );
  }
}
