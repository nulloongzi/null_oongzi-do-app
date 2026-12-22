// center_popup.dart — 지도 위 가운데에 뜨는 팝업 카드(로그인 · 프로필 · 도시락)의 공통 껍데기.
// 웹 #profileOverlay / #lunchboxOverlay: 갈색 딤 + 뒤 흐림. 도시락·프로필은 누른 버튼에서 나온다.
import 'dart:ui' show ImageFilter;
import 'package:flutter/material.dart';
import '../theme.dart';

/// 지도 왼쪽 아래 버튼들 — 도시락·내 카드 팝업이 여기서 나와 여기로 돌아간다. 붙이는 곳은 map_screen.
final lunchboxFabKey = GlobalKey();
final profileFabKey = GlobalKey();

/// [button] 에서 커지며 나오고, 닫으면 그 버튼으로 돌아가는 가운데 팝업(M05). 웹 js/popup-motion.js 와 같은 값.
/// [popup] 은 [CenterPopup] 에 같은 버튼을 [CenterPopup.from] 으로 준다.
Future<void> showFromButton(
  BuildContext context, {
  required String label,
  required Widget popup,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: false, // 딤·흐림·바깥 탭은 CenterPopup 이 맡는다
  barrierLabel: label,
  barrierColor: Colors.transparent,
  transitionDuration: _popIn,
  pageBuilder: (_, _, _) => popup,
  transitionBuilder: (_, anim, _, child) => FadeTransition(
    opacity: CurvedAnimation(
      parent: anim,
      curve: const Interval(0, 0.52, curve: Curves.easeOut),
      reverseCurve: const Interval(0, 0.55),
    ),
    child: child,
  ),
);

const _popIn = Duration(milliseconds: 420);
const _popInCurve = Cubic(0.34, 1.36, 0.64, 1);
const _popOutCurve = FlippedCurve(Cubic(0.5, 0, 0.75, 0.6));

class CenterPopup extends StatelessWidget {
  final Widget child;
  final VoidCallback? onBarrierTap; // null 이면 지금 화면을 닫는다
  final GlobalKey? from; // 이 버튼에서 나온다(showFromButton). null 이면 아래에서 떠오른다
  const CenterPopup({
    super.key,
    required this.child,
    this.onBarrierTap,
    this.from,
  });

  // 화면 가운데에서 버튼 가운데까지. 버튼이 안 보이면(픽업 탭·딥링크) 화면 아래쪽에서
  Offset _away(Size screen) {
    final box = from?.currentContext?.findRenderObject();
    final center = screen.center(Offset.zero);
    return box is RenderBox && box.hasSize
        ? box.localToGlobal(box.size.center(Offset.zero)) - center
        : Offset(0, screen.height / 2);
  }

  Widget _fromButton(BuildContext context, Widget card) {
    final screen = MediaQuery.sizeOf(context);
    final route = ModalRoute.of(context)!.animation!;
    return AnimatedBuilder(
      animation: route,
      builder: (_, child) {
        final v = route.status == AnimationStatus.reverse
            ? _popOutCurve.transform(route.value)
            : _popInCurve.transform(route.value);
        return Transform.translate(
          offset: _away(screen) * (1 - v),
          child: Transform.scale(scale: 0.12 + 0.88 * v, child: child),
        );
      },
      child: card,
    );
  }

  // 카드 탭 흡수(닫기 방지)
  // Material: 안쪽 입력 칸·눌림 효과·글자 기본값이 여기서 나온다(지도 위에 바로 뜨는 창이라 없다)
  Widget _card() => GestureDetector(
    onTap: () {},
    child: Material(type: MaterialType.transparency, child: child),
  );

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
        child: from != null
            ? _fromButton(context, _card())
            : TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.0, end: 1.0),
                duration: const Duration(milliseconds: 340),
                curve: Curves.easeOutBack,
                builder: (ctx, v, child) => Transform.translate(
                  offset: Offset(0, (1 - v) * 40),
                  child: Transform.scale(scale: 0.95 + 0.05 * v, child: child),
                ),
                child: _card(),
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
