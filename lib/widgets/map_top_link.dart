import 'package:flutter/material.dart';

import '../theme.dart';
import 'bounce_tap.dart';
import 'glass_surface.dart';

/// 지도 탭 줄 양끝의 둥근 링크(웹 .top-link) — 유리 바탕 원 40.
class MapTopLink extends StatelessWidget {
  final String label; // 스크린리더용 이름
  final VoidCallback onTap;
  final Widget child;
  const MapTopLink({
    super.key,
    required this.label,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: BounceTap(
      onTap: onTap,
      child: GlassSurface(
        radius: BorderRadius.circular(20),
        // 38 + 유리 테두리 1×2 = 40
        child: SizedBox(width: 38, height: 38, child: Center(child: child)),
      ),
    ),
  );
}

/// 인스타그램 선 글리프(웹 #instaLink svg 와 같은 24 격자, 20px).
class InstaGlyph extends StatelessWidget {
  const InstaGlyph({super.key});

  @override
  Widget build(BuildContext context) =>
      const CustomPaint(size: Size.square(20), painter: _InstaPainter());
}

class _InstaPainter extends CustomPainter {
  const _InstaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = NurungjiColors.dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(3, 3, 18, 18),
        const Radius.circular(5.5),
      ),
      line,
    );
    canvas.drawCircle(const Offset(12, 12), 4.2, line);
    canvas.drawCircle(
      const Offset(17.3, 6.7),
      1.25,
      Paint()..color = NurungjiColors.dark,
    );
  }

  @override
  bool shouldRepaint(_InstaPainter old) => false;
}
