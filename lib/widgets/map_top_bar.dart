// map_top_bar.dart — 지도 위쪽 한 줄: 고객센터 · 사용설명서 · [동호회|픽업] · 자리(확성기) · 검색.
// 아이콘을 누르면 그 아이콘에서 물방울처럼 내려와 옆으로 퍼지며 창이 된다(웹 js/top-bar.js 포팅, M24).
// 창은 한 번에 하나. 자리 창만 접힌 모습(한 줄 띠)이 따로 있다.
// 무엇이 열렸는지는 지도 화면이 갖는다(뒤로가기로 닫아야 해서). 여기는 모양과 움직임만 맡는다.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../services/i18n.dart';
import '../theme.dart';
import 'bounce_tap.dart';

enum TopPanel { help, guide, room, search }

const double kTopBarTop = 12; // 화면 위 여백
const double kTopStripHeight = 44; // 자리 띠
const double _r = 20, _cy = 20, _top = 48; // 아이콘 반지름 · 중심 y · 창 윗변
const double _neck = 13.5, _flare = 11, _edge = 12; // 목 반폭 · 벌어지는 폭 · 옆 여백
const double _corner = 28;
const double _maxWidth = 460;
const Color _paper = Color(0xFFFFFEFA);

/// 한 줄(과 띠)의 아래 끝 — 지역·레벨 바, 결과 없음 안내가 이 아래에 놓인다.
double topBarBottom({required bool strip}) =>
    kTopBarTop + (strip ? _top + kTopStripHeight : 2 * _r);

class MapTopBar extends StatefulWidget {
  final TopPanel? open;
  final ValueChanged<TopPanel?> onOpen;
  final bool stripOn; // 자리 띠를 펴 두었는지
  final ValueChanged<bool> onStrip;
  final int places; // 갈 곳 수. 0 이면 띠도 배지도 없다
  final Widget strip;
  final Widget tabs;
  final Widget Function(BuildContext, TopPanel) panelBuilder;
  final bool searchDot; // 검색어·필터가 걸려 있음
  final bool loading;
  final double panelBottom; // 창이 가리지 않을 아래쪽 높이(버튼 자리)

  const MapTopBar({
    super.key,
    required this.open,
    required this.onOpen,
    required this.stripOn,
    required this.onStrip,
    required this.places,
    required this.strip,
    required this.tabs,
    required this.panelBuilder,
    this.searchDot = false,
    this.loading = false,
    this.panelBottom = 165,
  });

  @override
  State<MapTopBar> createState() => _MapTopBarState();
}

/// 창 하나의 움직임: v = 아래로 내려온 정도, w = 옆으로 퍼진 정도(스프링 두 개).
class _Drop {
  double v = 0, vv = 0, w = 0, wv = 0;
  bool on = false;
  double height = kTopStripHeight;

  double get to => on ? 1 : 0;

  void step(double dt) {
    if (on) {
      vv += (210 * (1 - v) - 21 * vv) * dt;
      wv += (230 * ((v > 0.22 ? 1 : 0) - w) - 22 * wv) * dt;
    } else {
      // 모인 뒤 올라간다(넘침 없음)
      vv += (420 * ((w < 0.35 ? 0 : math.min(v, 0.45)) - v) - 41 * vv) * dt;
      wv += (460 * -w - 43 * wv) * dt;
    }
    v += vv * dt;
    w += wv * dt;
  }

  bool get moving =>
      (to - v).abs() + (to - w).abs() + (vv.abs() + wv.abs()) * 0.05 > 0.004;

  void settle() {
    v = w = to;
    vv = wv = 0;
  }

  /// 창이 거의 다 퍼진 뒤에 내용이 나타난다.
  double get opacity =>
      ((math.min(v, w) - 0.84) / 0.14).clamp(0.0, 1.0).toDouble();
}

class _MapTopBarState extends State<MapTopBar>
    with SingleTickerProviderStateMixin {
  final _drops = {for (final p in TopPanel.values) p: _Drop()};
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;
  TopPanel? _content; // 내용을 그려 둔 창(닫히는 동안에도 남는다)
  bool _roomAsStrip = true;

  bool get _showStrip =>
      widget.open == null && widget.stripOn && widget.places > 0;
  TopPanel? get _shown => widget.open ?? (_showStrip ? TopPanel.room : null);

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _apply();
  }

  @override
  void didUpdateWidget(covariant MapTopBar old) {
    super.didUpdateWidget(old);
    _apply();
  }

  void _apply() {
    if (widget.open != null) _content = widget.open;
    if (_shown == TopPanel.room) {
      _roomAsStrip = _showStrip;
      if (_showStrip) _drops[TopPanel.room]!.height = kTopStripHeight;
    }
    for (final e in _drops.entries) {
      e.value.on = e.key == _shown;
    }
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_ticker.isActive) _ticker.stop();
      for (final d in _drops.values) {
        d.settle();
      }
      _dropContent();
    } else if (!_ticker.isActive && _drops.values.any((d) => d.moving)) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  // 다 닫힌 창의 내용은 걷는다 — 다시 열면 새로 불러온다
  void _dropContent() {
    if (widget.open == null &&
        _content != null &&
        (_content == TopPanel.room && _roomAsStrip ||
            _drops[_content]!.opacity == 0)) {
      _content = null;
    }
  }

  void _tick(Duration now) {
    var left = math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    setState(() {
      for (; left > 0; left -= 0.004) {
        for (final d in _drops.values) {
          d.step(math.min(0.004, left));
        }
      }
      var moving = false;
      for (final d in _drops.values) {
        d.moving ? moving = true : d.settle();
      }
      _dropContent();
      if (!moving) _ticker.stop();
    });
  }

  void _onPanelSize(Size s) {
    final p = widget.open;
    if (!mounted || p == null || _drops[p]!.height == s.height) return;
    setState(() => _drops[p]!.height = s.height);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tap(TopPanel p) {
    if (widget.open == p) {
      widget.onOpen(null);
    } else if (p == TopPanel.room && widget.places > 0) {
      // 띠 접기/펴기. 다른 창이 열려 있었으면 띠로 돌아간다
      if (widget.open != null) {
        widget.onStrip(true);
        widget.onOpen(null);
      } else {
        widget.onStrip(!widget.stripOn);
      }
    } else {
      widget.onOpen(p);
    }
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final width = math.min(box.maxWidth, _maxWidth);
      final centers = {
        TopPanel.help: _edge + _r,
        TopPanel.guide: _edge + 46 + _r,
        TopPanel.room: width - _edge - 46 - _r,
        TopPanel.search: width - _edge - _r,
      };
      final maxPanel = math.max(
        240.0,
        box.maxHeight - kTopBarTop - _top - widget.panelBottom,
      );
      // 열리는 창을 닫히는 창 위에 그린다
      final order = [...TopPanel.values]
        ..sort((a, b) => (a == _shown ? 1 : 0) - (b == _shown ? 1 : 0));
      final room = _drops[TopPanel.room]!;
      final stripO = _roomAsStrip ? room.opacity : 0.0;
      final content = _content;
      final panelO = content == null || content == TopPanel.room && _roomAsStrip
          ? 0.0
          : _drops[content]!.opacity;
      return Stack(
        children: [
          // 창 바깥(지도·버튼)을 누르면 닫기만 한다
          if (widget.open != null)
            Positioned.fill(
              child: GestureDetector(
                key: const ValueKey('top_bar_veil'),
                behavior: HitTestBehavior.opaque,
                excludeFromSemantics: true,
                onTap: () => widget.onOpen(null),
              ),
            ),
          Positioned(
            top: kTopBarTop,
            bottom: 0,
            left: (box.maxWidth - width) / 2,
            width: width,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(
                      painter: _InkPainter([
                        for (final p in order)
                          _dropPath(_drops[p]!, centers[p]!, width),
                      ]),
                    ),
                  ),
                ),
                for (final p in TopPanel.values)
                  Positioned(
                    // 보이는 원은 40, 누르는 곳은 44
                    left: centers[p]! - 22,
                    top: -2,
                    child: _icon(p),
                  ),
                Positioned(
                  left: 104,
                  right: 104,
                  top: -2,
                  height: 44,
                  child: widget.tabs,
                ),
                if (widget.places > 0)
                  Positioned(
                    left: _edge,
                    right: _edge,
                    top: _top,
                    height: kTopStripHeight,
                    child: _fade(stripO, _showStrip, widget.strip),
                  ),
                if (content != null)
                  Positioned(
                    left: _edge,
                    right: _edge,
                    top: _top,
                    child: _fade(
                      panelO,
                      widget.open != null,
                      _MeasureSize(
                        onChange: _onPanelSize,
                        child: ConstrainedBox(
                          constraints: BoxConstraints(maxHeight: maxPanel),
                          child: GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            excludeFromSemantics: true,
                            onTap: () {}, // 창 빈 곳을 눌러도 닫히지 않게
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(_corner),
                              child: Material(
                                type: MaterialType.transparency,
                                child: KeyedSubtree(
                                  key: ValueKey(content),
                                  child: widget.panelBuilder(context, content),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      );
    },
  );

  Widget _fade(double o, bool live, Widget child) => IgnorePointer(
    ignoring: !live,
    child: ExcludeSemantics(
      excluding: !live,
      child: Opacity(
        opacity: o,
        child: Transform.translate(
          offset: Offset(0, (o - 1) * 10),
          child: child,
        ),
      ),
    ),
  );

  Widget _icon(TopPanel p) {
    final on = p == _shown;
    final badge = p == TopPanel.room && !on && widget.places > 0;
    final label = t(switch (p) {
      TopPanel.help => 'sp_title',
      TopPanel.guide => 'gd_title',
      TopPanel.room => 'tb_room',
      TopPanel.search => 'tb_search',
    });
    return Semantics(
      button: true,
      expanded: on,
      label: label,
      excludeSemantics: true,
      onTap: () => _tap(p),
      child: BounceTap(
        key: ValueKey('top_${p.name}'),
        scale: 0.9,
        onTap: () => _tap(p),
        child: SizedBox.square(
          dimension: 44,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              if (p == TopPanel.search && widget.loading)
                const SizedBox.square(
                  dimension: 17,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                )
              else
                CustomPaint(
                  size: const Size.square(21),
                  painter: _GlyphPainter(p, on ? 2.6 : 2),
                ),
              if (badge)
                Positioned(
                  top: -1,
                  right: -1,
                  child: Container(
                    key: const ValueKey('top_room_badge'),
                    constraints: const BoxConstraints(minWidth: 18),
                    height: 18,
                    padding: const EdgeInsets.symmetric(horizontal: 4),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: NurungjiColors.today,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Text(
                      widget.places > 99 ? '99+' : '${widget.places}',
                      textScaler: TextScaler.noScaling,
                      style: const TextStyle(
                        fontSize: 11,
                        height: 1,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              if (p == TopPanel.search && widget.searchDot)
                const Positioned(
                  key: ValueKey('top_search_dot'),
                  top: 5,
                  right: 5,
                  child: CircleAvatar(
                    radius: 4.5,
                    backgroundColor: NurungjiColors.urgent,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 원(아이콘) → 목 → 창으로 이어지는 한 덩어리의 윤곽.
Path _dropPath(_Drop d, double c, double width) {
  if (d.v < 0.002 && !d.on) {
    return Path()..addOval(Rect.fromCircle(center: Offset(c, _cy), radius: _r));
  }
  final dy = math.sqrt(_r * _r - _neck * _neck);
  final w = math.max(0.0, d.w);
  // 맨 끝 아이콘은 옆선이 곧게 이어지고 반대쪽만 퍼진다
  final flushL = c - _r <= _edge + 1, flushR = c + _r >= width - _edge - 1;
  final x0 = c - (flushL ? _r : _neck + (c - _edge - _neck) * w);
  final x1 = c + (flushR ? _r : _neck + (width - _edge - c - _neck) * w);
  final bottom = math.max(
    _cy + _r + (_top + d.height - _cy - _r) * math.max(0.0, d.v),
    _cy + dy + 1,
  );
  final rb = math.min(_corner, math.min((x1 - x0) / 2, (bottom - _cy) / 2));
  final rt = (bottom - _top - rb).clamp(0.0, _corner).toDouble();
  // 목이 벌어지는 폭 f, 창 윗모서리 r
  (double, double) shoulder(double dist) {
    final free = math.max(0.0, dist - _neck);
    final f = math.min(_flare, free);
    return (f, (free - f).clamp(0.0, rt).toDouble());
  }

  final y = math.min(_top, bottom - rb);
  final wide = bottom > _top;
  final p = Path()..moveTo(x0, bottom - rb);
  if (flushL) {
    p.lineTo(x0, _cy);
  } else {
    if (wide) {
      final (f, r) = shoulder(c - x0);
      p
        ..lineTo(x0, y + r)
        ..quadraticBezierTo(x0, y, x0 + r, y)
        ..lineTo(c - _neck - f, y)
        ..cubicTo(c - _neck - f / 4, y, c - _neck, y - 4, c - _neck, _cy + dy);
    } else {
      p.lineTo(c - _neck, _cy + dy);
    }
  }
  p.arcToPoint(
    flushR ? Offset(c + _r, _cy) : Offset(c + _neck, _cy + dy),
    radius: const Radius.circular(_r),
    largeArc: true,
  );
  if (!flushR && wide) {
    final (f, r) = shoulder(x1 - c);
    p
      ..cubicTo(c + _neck, y - 4, c + _neck + f / 4, y, c + _neck + f, y)
      ..lineTo(x1 - r, y)
      ..quadraticBezierTo(x1, y, x1, y + r);
  }
  return p
    ..lineTo(x1, bottom - rb)
    ..quadraticBezierTo(x1, bottom, x1 - rb, bottom)
    ..lineTo(x0 + rb, bottom)
    ..quadraticBezierTo(x0, bottom, x0, bottom - rb)
    ..close();
}

class _InkPainter extends CustomPainter {
  final List<Path> paths;
  _InkPainter(this.paths);

  @override
  void paint(Canvas canvas, Size size) {
    final shadow = Paint()
      ..color = const Color(0x385D4037)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7);
    final fill = Paint()..color = _paper;
    for (final p in paths) {
      canvas.drawPath(p.shift(const Offset(0, 5)), shadow);
    }
    for (final p in paths) {
      canvas.drawPath(p, fill);
    }
  }

  @override
  bool shouldRepaint(_InkPainter old) => true;
}

/// 선 글리프(24 격자) — 웹 index.html 의 .tb-icon svg 와 같은 그림.
class _GlyphPainter extends CustomPainter {
  final TopPanel panel;
  final double stroke;
  const _GlyphPainter(this.panel, this.stroke);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final line = Paint()
      ..color = NurungjiColors.dark
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final p = Path();
    switch (panel) {
      case TopPanel.help:
        const r = Radius.circular(1.5);
        p
          ..moveTo(4, 5.5)
          ..lineTo(20, 5.5)
          ..arcToPoint(const Offset(21.5, 7), radius: r)
          ..lineTo(21.5, 15.5)
          ..arcToPoint(const Offset(20, 17), radius: r)
          ..lineTo(12, 17)
          ..lineTo(7.5, 20.8)
          ..lineTo(7.5, 17)
          ..lineTo(4, 17)
          ..arcToPoint(const Offset(2.5, 15.5), radius: r)
          ..lineTo(2.5, 7)
          ..arcToPoint(const Offset(4, 5.5), radius: r)
          ..close();
        for (final x in [8.0, 12.0, 16.0]) {
          p
            ..moveTo(x, 11.2)
            ..lineTo(x + 0.01, 11.2);
        }
      case TopPanel.guide:
        p
          ..moveTo(12, 6.5)
          ..cubicTo(10, 4.8, 6.5, 4.3, 3, 5)
          ..lineTo(3, 18.5)
          ..cubicTo(6.5, 17.8, 10, 18.3, 12, 20)
          ..cubicTo(14, 18.3, 17.5, 17.8, 21, 18.5)
          ..lineTo(21, 5)
          ..cubicTo(17.5, 4.3, 14, 4.8, 12, 6.5)
          ..close()
          ..moveTo(12, 6.5)
          ..lineTo(12, 20);
      case TopPanel.room:
        p
          ..moveTo(4, 10)
          ..lineTo(4, 14)
          ..lineTo(7.5, 14)
          ..lineTo(17, 19)
          ..lineTo(17, 5)
          ..lineTo(7.5, 10)
          ..close()
          ..moveTo(8, 14.5)
          ..lineTo(9.2, 19.5)
          ..lineTo(11.8, 19.5)
          ..lineTo(10.8, 15.5)
          ..moveTo(20, 9.5)
          ..arcToPoint(
            const Offset(20, 14.5),
            radius: const Radius.circular(4),
          );
      case TopPanel.search:
        p
          ..addOval(
            Rect.fromCircle(center: const Offset(10.5, 10.5), radius: 6.5),
          )
          ..moveTo(15.5, 15.5)
          ..lineTo(20.5, 20.5);
    }
    canvas.drawPath(p, line);
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.panel != panel || old.stroke != stroke;
}

/// 내용 크기가 바뀌면 알려 준다 — 창이 내용만큼 늘고 준다.
class _MeasureSize extends SingleChildRenderObjectWidget {
  final ValueChanged<Size> onChange;
  const _MeasureSize({required this.onChange, required super.child});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _MeasureRender(onChange);

  @override
  void updateRenderObject(BuildContext context, _MeasureRender render) =>
      render.onChange = onChange;
}

class _MeasureRender extends RenderProxyBox {
  ValueChanged<Size> onChange;
  Size? _old;
  _MeasureRender(this.onChange);

  @override
  void performLayout() {
    super.performLayout();
    if (size == _old) return;
    final now = _old = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (attached) onChange(now);
    });
  }
}

/// 한 줄 가운데의 동호회 | 픽업 알약(웹 .tab-bar). 보이는 높이 40, 누르는 곳 44.
class MapTabPill extends StatelessWidget {
  final String tab; // 'clubs' | 'pickup'
  final ValueChanged<String> onTab;
  const MapTabPill({super.key, required this.tab, required this.onTab});

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        top: 2,
        bottom: 2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: _paper,
            borderRadius: BorderRadius.circular(999),
            boxShadow: const [
              BoxShadow(
                color: Color(0x2E5D4037),
                blurRadius: 14,
                offset: Offset(0, 5),
              ),
            ],
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4),
        child: Row(children: [_btn('clubs'), _btn('pickup')]),
      ),
    ],
  );

  Widget _btn(String key) {
    final on = tab == key;
    return Expanded(
      child: Semantics(
        button: true,
        selected: on,
        child: BounceTap(
          onTap: () => onTab(key),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 4),
              decoration: BoxDecoration(
                // 투명 노랑 → 노랑: 회색을 거치지 않게
                color: NurungjiColors.yellow.withValues(alpha: on ? 1 : 0),
                borderRadius: BorderRadius.circular(999),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  t(key),
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: on ? NurungjiColors.dark : NurungjiColors.brown,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
