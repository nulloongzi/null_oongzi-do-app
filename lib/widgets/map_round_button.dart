// map_round_button.dart — 내 장소 화면들의 지도 위 둥근 버튼(40)과 같은 바탕의 알약. 지도 첫 화면(MapTopBar)과 같은 크기.
import 'package:flutter/material.dart';

import '../theme.dart';
import 'bounce_tap.dart';

/// 지도 위에 뜬 알약·원의 바탕.
BoxDecoration mapFloating(BorderRadius? radius) => BoxDecoration(
  color: const Color(0xFFFFFEFA), // 웹 .tab-bar · MapTopBar 와 같은 종이색
  shape: radius == null ? BoxShape.circle : BoxShape.rectangle,
  borderRadius: radius,
  boxShadow: const [
    BoxShadow(color: Color(0x2E5D4037), blurRadius: 14, offset: Offset(0, 5)),
  ],
);

/// 위쪽 줄의 둥근 버튼(40).
class MapRoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const MapRoundButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    child: BounceTap(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: mapFloating(null),
        child: Icon(icon, size: 21, color: NurungjiColors.dark),
      ),
    ),
  );
}
