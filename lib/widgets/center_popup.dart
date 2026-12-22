// center_popup.dart — 지도 위 가운데에 뜨는 팝업 카드(로그인 · 프로필 · 도시락)의 공통 껍데기.
// 웹 #profileOverlay / #lunchboxOverlay: 갈색 딤 + 뒤 흐림, 카드가 아래에서 통통 튀어 오른다.
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../theme.dart';

class CenterPopup extends StatelessWidget {
  final Widget child;
  final VoidCallback? onBarrierTap; // null 이면 지금 화면을 닫는다
  const CenterPopup({super.key, required this.child, this.onBarrierTap});

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onBarrierTap ?? () => Navigator.of(context).maybePop(),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
            child: const ColoredBox(color: NurungjiColors.dim),
          ),
        ),
      ),
      Center(
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.0, end: 1.0),
          duration: const Duration(milliseconds: 340),
          curve: Curves.easeOutBack, // 통통 스프링(웹 slideUp)
          builder: (ctx, v, child) => Transform.translate(
            offset: Offset(0, (1 - v) * 40),
            child: Transform.scale(scale: 0.95 + 0.05 * v, child: child),
          ),
          // 카드 탭 흡수(닫기 방지)
          // Material: 안쪽 입력 칸·눌림 효과·글자 기본값이 여기서 나온다(지도 위에 바로 뜨는 창이라 없다)
          child: GestureDetector(
            onTap: () {},
            child: Material(type: MaterialType.transparency, child: child),
          ),
        ),
      ),
    ],
  );
}

/// 웹 --glass-bg-darker 카드: 크림 반투명 + 흐림, 흰 테두리, 모서리 28.
class GlassCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  const GlassCard({super.key, required this.child, required this.padding});

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(NurungjiRadius.sheet);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: radius,
        boxShadow: const [
          BoxShadow(
            color: Color(0x265D4037),
            blurRadius: 50,
            offset: Offset(0, 20),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: Container(
            padding: padding,
            decoration: BoxDecoration(
              color: NurungjiColors.glassCream,
              borderRadius: radius,
              border: Border.all(color: const Color(0xB3FFFFFF)),
            ),
            child: child,
          ),
        ),
      ),
    );
  }
}
