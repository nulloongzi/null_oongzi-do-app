// dashed_border.dart — 둥근 모서리 점선 테두리(웹 border: 1.5px dashed). 빈 칸·구분선에 쓴다.
import 'package:flutter/material.dart';

const _dashColor = Color(0x66BCAAA4); // rgba(188,170,164,.4)

class DashedBorder extends StatelessWidget {
  final Widget child;
  final bool enabled;
  final double radius;
  final Color color;
  const DashedBorder({
    super.key,
    required this.child,
    this.enabled = true,
    this.radius = 16,
    this.color = _dashColor,
  });

  @override
  Widget build(BuildContext context) => CustomPaint(
    foregroundPainter: enabled ? _DashPainter(radius, color) : null,
    child: child,
  );
}

class _DashPainter extends CustomPainter {
  final double radius;
  final Color color;
  const _DashPainter(this.radius, this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const width = 1.5, dash = 4.5, gap = 3.5;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          (Offset.zero & size).deflate(width / 2),
          Radius.circular(radius),
        ),
      );
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = width;
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += dash + gap) {
        canvas.drawPath(m.extractPath(d, d + dash), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashPainter old) =>
      old.radius != radius || old.color != color;
}

/// 가로 점선 한 줄(웹 border-top: 1px dashed).
class DashedLine extends StatelessWidget {
  final Color color;
  const DashedLine({super.key, this.color = _dashColor});

  @override
  Widget build(BuildContext context) => SizedBox(
    height: 1,
    width: double.infinity,
    child: CustomPaint(painter: _LinePainter(color)),
  );
}

class _LinePainter extends CustomPainter {
  final Color color;
  const _LinePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    for (var x = 0.0; x < size.width; x += 6) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 3, 1), paint);
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) => old.color != color;
}
