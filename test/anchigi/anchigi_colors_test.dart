// 안치기 자리 색 — 웹 anchigi.html --pos-* 와 같은 한 벌인지, 글자가 읽히는지.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/widgets/anchigi/anchigi_colors.dart';

double _contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
}

void main() {
  test('6인제 · 9인제 자리마다 색이 있다', () {
    for (final p in ['S', 'OP', 'OH', 'MB', 'Li']) {
      expect(agPosColors.containsKey(p), isTrue, reason: p);
    }
    for (final p in ['S9', 'QK', 'L9', 'R9', 'CH', 'BK']) {
      expect(agPosColors.containsKey(p), isTrue, reason: p);
    }
  });

  test('채움 위 글자 · 흰 바탕 글자 모두 4.5:1 이상', () {
    agPosColors.forEach((p, c) {
      expect(
        _contrast(c.fill, c.onFill),
        greaterThanOrEqualTo(4.5),
        reason: '$p fill',
      );
      expect(
        _contrast(Colors.white, c.ink),
        greaterThanOrEqualTo(4.5),
        reason: '$p ink',
      );
    });
  });

  test('웹과 같은 값', () {
    expect(agPosColor('S').fill, const Color(0xFFFAC710));
    expect(agPosColor('OP').fill, const Color(0xFFBF360C));
    expect(agPosColor('OH').fill, const Color(0xFF84675D));
    expect(agPosColor('MB').fill, const Color(0xFF4E342E));
    expect(agPosColor('Li').fill, const Color(0xFF00796B));
  });

  test('티어는 모양으로: 주 채움, 가능 · 도전 흰 바탕, 해제 회색', () {
    expect(agTierStyle('OP', 'main').bg, agPosColor('OP').fill);
    expect(agTierStyle('OP', 'sub').bg, Colors.white);
    expect(agTierStyle('OP', 'want').bg, Colors.white);
    expect(agTierStyle('OP', null).fg, isNot(agPosColor('OP').ink));
  });
}
