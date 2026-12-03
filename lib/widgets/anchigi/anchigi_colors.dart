// anchigi_colors.dart — 안치기 자리 색. 웹 anchigi.html :root --pos-* 와 같은 한 벌.
// 명단 칩과 코트 배지가 같은 색을 쓴다(웹·앱 모두).
// 토큰 색을 쓰되 흰 글자가 4.5:1 넘게 고른 값:
//   OP 는 주황 urgent(#ff7043, 흰 글자 2.7:1) 대신 urgentInk,
//   Li 는 픽업 청록(#13a89e, 3.0:1) 대신 한 단계 짙은 청록,
//   S 는 노랑 바탕에 진갈 글자, 흰 바탕 글자로는 짙은 금색.
// 티어는 모양으로 가른다: 주 = 채움, 가능 = 테두리, 도전 = 흐린 테두리, 해제 = 회색.
import 'package:flutter/material.dart';

import '../../design_tokens.g.dart';

/// 한 자리의 색: 채움 · 채움 위 글자 · 흰 바탕 위 글자(테두리).
typedef AgPosColor = ({Color fill, Color onFill, Color ink});

const AgPosColor _s = (
  fill: NurungjiColors.yellow,
  onFill: NurungjiColors.dark,
  ink: Color(0xFF8A6400),
);
const AgPosColor _op = (
  fill: NurungjiColors.urgentInk,
  onFill: Colors.white,
  ink: NurungjiColors.urgentInk,
);
const AgPosColor _oh = (
  fill: NurungjiColors.brown,
  onFill: Colors.white,
  ink: NurungjiColors.brown,
);
const AgPosColor _mb = (
  fill: NurungjiColors.dark,
  onFill: Colors.white,
  ink: NurungjiColors.dark,
);
const AgPosColor _li = (
  fill: Color(0xFF00796B),
  onFill: Colors.white,
  ink: Color(0xFF00796B),
);
const AgPosColor _ch = (
  fill: Color(0xFF5C6BC0),
  onFill: Colors.white,
  ink: Color(0xFF5C6BC0),
);

/// 자리 키(6인제 S·OP·OH·MB·Li, 9인제 S9·QK·L9·R9·CH·BK) → 색.
/// 9인제는 비슷한 일을 하는 6인제 자리 색을 빌린다(웹 .pos.* 와 같다).
const Map<String, AgPosColor> agPosColors = {
  'S': _s,
  'OP': _op,
  'OH': _oh,
  'MB': _mb,
  'Li': _li,
  'S9': _s,
  'QK': _mb,
  'L9': _oh,
  'R9': _op,
  'CH': _ch,
  'BK': _li,
};

AgPosColor agPosColor(String pos) =>
    agPosColors[pos] ??
    (
      fill: NurungjiColors.brown,
      onFill: Colors.white,
      ink: NurungjiColors.brown,
    );

/// 명단 칩 모양: 바탕 · 테두리 · 글자색.
({Color bg, Border? border, Color fg}) agTierStyle(String pos, String? tier) {
  final c = agPosColor(pos);
  return switch (tier) {
    'main' => (
      bg: c.fill,
      border: Border.all(color: c.fill, width: 1.5),
      fg: c.onFill,
    ),
    'sub' => (
      bg: Colors.white,
      border: Border.all(color: c.ink, width: 1.5),
      fg: c.ink,
    ),
    'want' => (
      bg: Colors.white,
      border: Border.all(color: c.ink.withValues(alpha: .45), width: 1.5),
      fg: c.ink,
    ),
    _ => (
      bg: NurungjiColors.chipBg,
      border: Border.all(color: NurungjiColors.chipBg, width: 1.5),
      fg: NurungjiColors.chipFg,
    ),
  };
}
