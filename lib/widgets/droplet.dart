// droplet.dart — 위쪽 창(map_top_bar.dart)의 물방울 움직임. 위젯을 모르는 순수 계산이다.
// 웹 js/droplet.js 와 같은 식·같은 값이다. 한쪽을 고치면 다른 쪽도 고친다. M24
//
// 애플 다이내믹 아일랜드처럼 덩어리(몸)는 언제나 하나다.
//   펼 때: 아이콘에서 방울이 맺혀 떨어지고 → 좌우로 퍼지고 → 아래로 늘어나며 출렁인다.
//   바꿀 때: 몸은 그대로 두고 목만 옛 아이콘에서 끊어져 새 아이콘에 붙는다.
//   접을 때: 방울로 모여 아이콘에 빨려 들고, 아이콘이 통 튄다.
// 목은 아이콘 원과 몸 사이에 접하는 원(반지름 rho)이다. 멀어지면 저절로 가늘어지다 끊긴다.
import 'dart:math' as math;
import 'dart:ui';

const double kDropR = 20, kDropCy = 20; // 아이콘 반지름 · 중심 y
const double kDropTop = 48, kDropEdge = 12; // 창 윗변 · 옆 여백
const double kDropCorner = 28; // 멈췄을 때 창 모서리
const double _neck = 8; // 멈췄을 때 목 굵기

double _clamp(double x, double a, double b) => math.min(b, math.max(a, x));

/// 목표를 넘친 만큼은 고무줄처럼 줄인다(최대 max).
double _rubber(double over, double max) =>
    over > 0 ? max * (1 - math.exp(-over / max)) : over;

/// 용수철. response 는 한 번 흔들리는 데 걸리는 초(작을수록 빠름), damping 은 잦아드는 정도
/// (1 이면 튕기지 않고 0.6 이면 한 번 또렷이 튕긴다). 속도를 이어받아 도중에 방향을 바꿔도 안 끊긴다.
class _Spring {
  double x, v = 0;
  _Spring(this.x);

  void step(double to, double response, double damping, double dt) {
    final om = 2 * math.pi / response;
    v += (om * om * (to - x) - 2 * damping * om * v) * dt;
    x += v * dt;
  }

  bool far(double to) => (x - to).abs() + v.abs() * 0.04 > 0.12;
}

class _Icon {
  double c;
  _Spring r = _Spring(kDropR), neck = _Spring(0);
  _Icon(this.c);
}

/// 화면에 보일 몸.
class DropBody {
  final double l, r, t, b, corner;
  final double sag, bulgeL, bulgeR; // 아래가 처지는 만큼 · 옆이 부푸는 만큼
  const DropBody(
    this.l,
    this.r,
    this.t,
    this.b,
    this.corner,
    this.sag,
    this.bulgeL,
    this.bulgeR,
  );
}

class _Fillet {
  final double x, y, rho, bx, by;
  final bool corner;
  const _Fillet(this.x, this.y, this.rho, this.bx, this.by, this.corner);
}

class _Neck {
  final double r;
  final _Fillet left, right;
  final Offset a, z;
  final bool large;
  const _Neck(this.r, this.left, this.right, this.a, this.z, this.large);
}

class Droplet {
  final List<_Icon> _icons;
  double width;
  int owner = -1; // 몸이 붙어 있는 아이콘
  bool open = false;
  double height = 44;
  int pressed = -1;
  bool alive = false; // 몸이 아이콘 밖에 있는지
  bool _spread = false; // 방울이 떨어져 퍼지는 중인지
  double _bounce = 0.6; // 아랫변이 튕기는 정도. 멀리 갈수록 덜 튕긴다
  _Spring _l = _Spring(0), _r = _Spring(0), _t = _Spring(0), _b = _Spring(0);

  /// centers: 아이콘 중심 x(왼쪽부터), width: 한 줄의 폭
  Droplet(List<double> centers, this.width)
    : _icons = [for (final c in centers) _Icon(c)];

  double iconScale(int i) => _icons[i].r.x / kDropR;

  /// 아랫변의 지금 위치(넘침을 재는 테스트용).
  double get bottom => _b.x;

  void resize(List<double> centers, double w) {
    width = w;
    for (var i = 0; i < centers.length; i++) {
      _icons[i].c = centers[i];
    }
  }

  /// i 번 아이콘에 높이 h 인 창을 편다. i < 0 이면 접는다.
  void to(int i, [double h = 0]) {
    open = i >= 0;
    if (!open) return;
    final from = alive ? _b.x : kDropTop + 40;
    owner = i;
    height = h;
    _bounce =
        0.58 + 0.18 * _clamp(((kDropTop + h - from).abs() - 60) / 260, 0, 1);
  }

  void settle() {
    for (final (i, ic) in _icons.indexed) {
      ic.r = _Spring(kDropR);
      ic.neck = _Spring(open && i == owner ? _neck : 0);
    }
    alive = _spread = open;
    if (!open) return;
    _l = _Spring(kDropEdge);
    _r = _Spring(width - kDropEdge);
    _t = _Spring(kDropTop);
    _b = _Spring(kDropTop + height);
  }

  void step(double dt) {
    if (open && !alive) {
      // 맺힌다: 아이콘 안의 작은 방울에서 시작
      final own = _icons[owner];
      alive = true;
      _spread = false;
      _l = _Spring(own.c - 12);
      _r = _Spring(own.c + 12);
      _t = _Spring(kDropCy - 10);
      _b = _Spring(kDropCy + 14)..v = 420;
      own.neck = _Spring(_neck);
      own.r.v -= 130; // 방울만큼 아이콘이 홀쭉해진다
    }
    if (alive) _stepBody(_icons[owner], dt);
    // 목: 옛 아이콘에서 먼저 가늘어진 뒤 새 아이콘에 붙는다
    final busy = _icons.indexed.any((e) => e.$1 != owner && e.$2.neck.x > 2);
    for (final (i, ic) in _icons.indexed) {
      final on = alive && i == owner;
      if (on ? !busy : ic.neck.x > 0) {
        on
            ? ic.neck.step(_neck, 0.39, 0.53, dt)
            : ic.neck.step(-1, 0.31, 0.83, dt);
      }
      if (!on && ic.neck.x <= 0.2 && ic.neck.x != 0) {
        ic.neck = _Spring(0);
        ic.r.v += 60; // 끊긴 목이 아이콘으로 되돌아온다
      }
      i == pressed
          ? ic.r.step(kDropR - 1.8, 0.18, 0.9, dt)
          : ic.r.step(kDropR, 0.34, 0.42, dt);
    }
  }

  void _stepBody(_Icon own, double dt) {
    final c = own.c, w = _r.x - _l.x, h = _b.x - _t.x;
    if (open) {
      if (_b.x > kDropTop + 24) _spread = true;
      if (_spread) {
        _l.step(kDropEdge, 0.4, 0.62, dt);
        _r.step(width - kDropEdge, 0.4, 0.62, dt);
        _t.step(kDropTop, 0.39, 0.65, dt);
        // 옆으로 먼저 퍼지고 아래는 조금 늦게 따라온다
        final wide = _clamp((w / (width - 2 * kDropEdge) - 0.3) / 0.5, 0, 1);
        _b.step(kDropTop + 44 + (height - 44) * wide, 0.42, _bounce, dt);
      } else {
        _l.step(c - 15, 0.31, 0.75, dt);
        _r.step(c + 15, 0.31, 0.75, dt);
        _t.step(kDropTop - 4, 0.46, 0.73, dt);
        _b.step(kDropTop + 40, 0.35, 0.6, dt);
      }
      return;
    }
    _spread = false;
    final small = w < 78 && h < 74;
    final half = small ? 13 : 19;
    _l.step(c - half, 0.34, 0.84, dt);
    _r.step(c + half, 0.34, 0.84, dt);
    _t.step(small ? kDropCy - 12 : kDropTop, 0.32, 0.8, dt);
    _b.step(small ? kDropCy + 10 : kDropTop + 36, 0.35, 0.84, dt);
    if (small && _b.x < kDropCy + kDropR - 1) {
      alive = false; // 다 빨려 들었다: 아이콘이 통 튄다
      own.neck = _Spring(0);
      own.r.v += 170;
    }
  }

  bool get moving {
    if (alive != open) return true;
    if (open &&
        (_l.far(kDropEdge) ||
            _r.far(width - kDropEdge) ||
            _t.far(kDropTop) ||
            _b.far(kDropTop + height))) {
      return true;
    }
    return _icons.indexed.any(
      (e) =>
          e.$2.r.far(e.$1 == pressed ? kDropR - 1.8 : kDropR) ||
          e.$2.neck.far(open && e.$1 == owner ? _neck : 0),
    );
  }

  /// 내용이 들어설 만큼 몸이 커졌는지.
  bool get roomy =>
      alive &&
      _spread &&
      open &&
      _r.x - _l.x > (width - 2 * kDropEdge) * 0.86 &&
      (_b.x - kDropTop - height).abs() < math.max(20, height * 0.3);

  /// 넘침을 줄이고, 빠를수록 모서리가 둥글고 변이 부푼 몸. 없으면 null.
  DropBody? get body {
    if (!alive) return null;
    final right = width - kDropEdge;
    final l = kDropEdge - _rubber(kDropEdge - _l.x, 5);
    final r = right + _rubber(_r.x - right, 5);
    final b = _b.x;
    final t = math.min(math.max(_t.x, kDropCy + kDropR + 1 - (r - l)), b - 8);
    final speed = _b.v.abs() + _l.v.abs() * 0.5 + _r.v.abs() * 0.5;
    final w = r - l, h = b - t;
    final corner = math.min(
      kDropCorner + _clamp(speed * 0.045, 0, 44),
      math.min(w / 2, h / 2),
    );
    final hx = w / 2 - corner, hy = h / 2 - corner;
    double bulge(double v) =>
        _clamp(v * 0.008, -hy * 0.1, math.min(7, hy * 0.2));
    return DropBody(
      l,
      r,
      t,
      b,
      corner,
      // 빨리 줄어들 때는 반대로 오목해진다
      _clamp(
        _b.v * 0.012,
        -hx * 0.12,
        math.min(16, hx * 0.3 * math.min(1, hx / corner)),
      ),
      bulge(-_l.v),
      bulge(_r.v),
    );
  }

  /// 아이콘 원과 몸 윗변(또는 윗모서리 원)에 함께 접하는 원. side: -1 왼쪽, 1 오른쪽
  static _Fillet? _fillet(
    _Icon ic,
    double r,
    DropBody b,
    double rho,
    int side,
  ) {
    final ra = r + rho, dy = b.t - rho - kDropCy;
    final cx = side < 0 ? b.l + b.corner : b.r - b.corner;
    final cy = b.t + b.corner;
    final flat = ra * ra - dy * dy;
    if (flat >= 0) {
      final x = ic.c + side * math.sqrt(flat);
      if (side < 0 ? x >= cx : x <= cx) {
        return _Fillet(x, b.t - rho, rho, x, b.t, false);
      }
    }
    final rb = b.corner + rho, dx = cx - ic.c, dd = cy - kDropCy;
    final d = math.sqrt(dx * dx + dd * dd);
    if (d < 0.01) return null;
    final a = (ra * ra - rb * rb + d * d) / (2 * d);
    final q2 = ra * ra - a * a;
    if (q2 < 0) return null;
    final q = math.sqrt(q2) * side;
    final x = ic.c + a * dx / d + q * dd / d;
    final y = kDropCy + a * dd / d - q * dx / d;
    return _Fillet(
      x,
      y,
      rho,
      cx + (x - cx) * b.corner / rb,
      cy + (y - cy) * b.corner / rb,
      true,
    );
  }

  static _Neck? _neckOf(_Icon ic, DropBody b) {
    if (ic.neck.x <= 0.2) return null;
    final r = ic.r.x, gap = math.max(0.0, b.t - kDropCy - r);
    final rho = gap / 2 + ic.neck.x * math.pow(8 / math.max(8, gap), 1.5);
    // 맨 끝 아이콘은 옆선이 창과 나란해질수록 목이 펴져 곧은 선이 된다
    _Fillet? side(int s) {
      final off = (s < 0 ? ic.c - r - b.l : ic.c + r - b.r).abs();
      final f = _clamp(1 - off / 12, 0, 1) * _clamp(ic.neck.x / _neck, 0, 1);
      return _fillet(ic, r, b, rho + 600 * f * f * f * f, s);
    }

    final p = side(-1), q = side(1);
    if (p == null || q == null || p.x + p.rho > q.x - q.rho - 0.6) {
      return null; // 끊겼다
    }
    Offset touch(_Fillet f) => Offset(
      ic.c + (f.x - ic.c) * r / (r + f.rho),
      kDropCy + (f.y - kDropCy) * r / (r + f.rho),
    );
    final a = touch(p), z = touch(q);
    var turn =
        math.atan2(z.dy - kDropCy, z.dx - ic.c) -
        math.atan2(a.dy - kDropCy, a.dx - ic.c);
    if (turn < 0) turn += 2 * math.pi;
    return _Neck(r, p, q, a, z, turn > math.pi);
  }

  /// 아이콘 원들과 몸의 윤곽.
  List<Path> paths() {
    final b = body, necks = <_Neck>[], out = <Path>[];
    for (final ic in _icons) {
      var n = b == null ? null : _neckOf(ic, b);
      // 옆 목과 겹치면 아직 붙지 않는다
      if (n != null && necks.isNotEmpty && n.left.bx < necks.last.right.bx) {
        n = null;
      }
      if (n != null) {
        necks.add(n);
      } else {
        out.add(
          Path()..addOval(
            Rect.fromCircle(
              center: Offset(ic.c, kDropCy),
              radius: math.max(1, ic.r.x),
            ),
          ),
        );
      }
    }
    if (b != null) out.add(_bodyPath(b, necks));
    return out;
  }

  static Path _bodyPath(DropBody b, List<_Neck> necks) {
    final k = b.corner, mx = (b.l + b.r) / 2, q = k * 0.5523;
    final hx = (b.r - b.l) / 2 - k, hy = (b.b - b.t) / 2 - k;
    // 아래 모서리와 변이 꺾이지 않고 이어지도록 만나는 점의 기울기를 맞춘다
    final dip = hx > 0.5 ? 2 * b.sag / hx : 0.0;
    final outL = hy > 0.5 ? 1.5 * b.bulgeL / hy : 0.0;
    final outR = hy > 0.5 ? 1.5 * b.bulgeR / hy : 0.0;
    final upper = b.t + k, lower = b.b - k;
    final p = Path()
      ..moveTo(b.l, lower)
      ..cubicTo(
        b.l - b.bulgeL,
        lower - hy * 2 / 3,
        b.l,
        upper + hy * 2 / 3,
        b.l,
        upper,
      );
    void arc(
      double radius,
      double x,
      double y, {
      bool cw = true,
      bool large = false,
    }) => p.arcToPoint(
      Offset(x, y),
      radius: Radius.circular(radius),
      clockwise: cw,
      largeArc: large,
    );
    if (necks.isEmpty || !necks.first.left.corner) arc(k, b.l + k, b.t);
    for (final n in necks) {
      final f = n.left, g = n.right;
      if (f.corner && f.by < upper) {
        arc(k, f.bx, f.by);
      } else {
        p.lineTo(f.bx, f.by);
      }
      arc(f.rho, n.a.dx, n.a.dy, cw: false);
      arc(n.r, n.z.dx, n.z.dy, large: n.large);
      arc(g.rho, g.bx, g.by, cw: false);
    }
    final last = necks.isEmpty ? null : necks.last.right;
    if (last == null || !last.corner) p.lineTo(b.r - k, b.t);
    if (last != null && last.corner && last.by >= upper) {
      p.lineTo(b.r, upper);
    } else {
      arc(k, b.r, upper);
    }
    final low = b.b + b.sag, mid = b.b + b.sag * 2 / 3;
    return p
      ..cubicTo(
        b.r,
        upper + hy * 2 / 3,
        b.r + b.bulgeR,
        lower - hy * 2 / 3,
        b.r,
        lower,
      )
      ..cubicTo(
        b.r - q * outR,
        lower + q,
        b.r - k + q,
        b.b - q * dip,
        b.r - k,
        b.b,
      )
      ..cubicTo(b.r - k - hx / 3, mid, mx + hx / 3, low, mx, low)
      ..cubicTo(mx - hx / 3, low, b.l + k + hx / 3, mid, b.l + k, b.b)
      ..cubicTo(
        b.l + k - q,
        b.b - q * dip,
        b.l + q * outL,
        lower + q,
        b.l,
        lower,
      )
      ..close();
  }
}
