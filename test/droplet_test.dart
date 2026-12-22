// 물방울 창(droplet.dart) — 어떤 순서로 눌러도 윤곽이 깨지지 않고 제자리에 멈춘다. 웹 tests/droplet.test.js 와 같은 검사.
import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/widgets/droplet.dart';

const _w = 360.0;
const _centers = [32.0, 78.0, _w - 78, _w - 32];

void _run(Droplet d, double seconds, [void Function()? each]) {
  for (var t = 0.0; t < seconds; t += 0.004) {
    d.step(0.004);
    _check(d);
    each?.call();
  }
}

void _check(Droplet d) {
  for (final p in d.paths()) {
    expect(p.getBounds().isFinite, isTrue);
  }
  final b = d.body;
  if (b == null) return;
  expect(b.l, greaterThanOrEqualTo(12 - 5.01));
  expect(b.r, lessThanOrEqualTo(_w - 12 + 5.01));
  expect(b.b, greaterThan(b.t));
}

void main() {
  for (var i = 0; i < 4; i++) {
    test('아이콘 $i: 펴면 한 번 튕기고 멈추고, 접으면 빨려 들며 아이콘이 튄다', () {
      final d = Droplet(_centers, _w)..to(i, 430);
      var over = 0.0;
      _run(d, 1.3, () => over = math.max(over, d.bottom - 478));
      expect(over, inExclusiveRange(3, 22));
      expect(d.moving, isFalse);
      expect(d.roomy, isTrue);
      d.to(-1);
      var widest = 0.0;
      _run(d, 1.2, () => widest = math.max(widest, d.iconScale(i) * kDropR));
      expect(d.alive, isFalse);
      expect(widest, inExclusiveRange(21.5, 26));
      expect(d.moving, isFalse);
    });
  }

  test('창에서 창으로 옮길 때 몸은 사라지지 않고 목은 하나만 남는다', () {
    for (var a = 0; a < 4; a++) {
      for (var b = 0; b < 4; b++) {
        if (a == b) continue;
        final d = Droplet(_centers, _w)..to(a, 430);
        d.settle();
        d.to(b, 150);
        _run(d, 1.2, () => expect(d.alive, isTrue));
        expect(d.moving, isFalse);
        expect(d.paths().length, 4); // 떨어진 원 셋 + 몸
      }
    }
  });

  test('움직이는 도중에 아무 때나 다시 눌러도 깨지지 않는다', () {
    final d = Droplet(_centers, _w);
    const next = [0, 2, -1, 3, 3, -1, -1, 1, 0, -1, 2, 1];
    for (var gap = 0.02; gap < 0.4; gap += 0.03) {
      for (final (n, i) in next.indexed) {
        d.to(i, n.isOdd ? 44 : 430);
        _run(d, gap);
      }
    }
    d.to(-1);
    _run(d, 1.5);
    expect(d.moving, isFalse);
    expect(d.alive, isFalse);
  });
}
