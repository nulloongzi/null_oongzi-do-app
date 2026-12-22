// map_top_bar.dart — 지도 위쪽 한 줄: 고객센터 · 사용설명서 · [동호회|픽업] · 자리(확성기) · 검색.
// 아이콘을 누르면 그 아이콘에서 물방울처럼 내려와 옆으로 퍼지며 창이 된다(웹 js/top-bar.js 포팅, M24).
// 모양과 움직임은 droplet.dart 가 계산한다. 몸은 언제나 하나라 창을 바꿔도 닫혔다 열리지 않고 이어진다.
// 창은 한 번에 하나. 자리 창만 접힌 모습(한 줄 띠)이 따로 있다.
// 무엇이 열렸는지는 지도 화면이 갖는다(뒤로가기로 닫아야 해서). 여기는 모양과 움직임만 맡는다.
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/scheduler.dart';

import '../services/i18n.dart';
import '../theme.dart';
import 'bounce_tap.dart';
import 'droplet.dart';

enum TopPanel { help, guide, room, search }

const double kTopBarTop = 12; // 화면 위 여백
const double kTopStripHeight = 44; // 자리 띠
const double _maxWidth = 460;
const Color _paper = Color(0xFFFFFEFA);

/// 한 줄(과 띠)의 아래 끝 — 지역·레벨 바, 결과 없음 안내가 이 아래에 놓인다.
double topBarBottom({required bool strip}) =>
    kTopBarTop + (strip ? kDropTop + kTopStripHeight : 2 * kDropR);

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

class _MapTopBarState extends State<MapTopBar>
    with SingleTickerProviderStateMixin {
  static const _strip = Object(); // 띠의 내용을 가리키는 열쇠
  final _drop = Droplet(_centers(360), 360);
  final _heights = {
    for (final p in TopPanel.values) p: kTopStripHeight,
  }; // 창마다 마지막으로 잰 높이
  final _shownness = <Object, double>{}; // 내용이 보이는 정도(0~1). 0 이 되면 걷는다
  late final Ticker _ticker = createTicker(_tick);
  Duration _last = Duration.zero;

  static List<double> _centers(double width) => [
    kDropEdge + kDropR,
    kDropEdge + 46 + kDropR,
    width - kDropEdge - 46 - kDropR,
    width - kDropEdge - kDropR,
  ];

  bool get _showStrip =>
      widget.open == null && widget.stripOn && widget.places > 0;
  TopPanel? get _shown => widget.open ?? (_showStrip ? TopPanel.room : null);
  Object? get _face => widget.open ?? (_showStrip ? _strip : null);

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
    final shown = _shown;
    _drop.to(
      shown == null ? -1 : shown.index,
      _showStrip ? kTopStripHeight : _heights[shown] ?? 0,
    );
    final face = _face;
    if (face != null) _shownness.putIfAbsent(face, () => 0);
    _run();
  }

  void _run() {
    if (MediaQuery.disableAnimationsOf(context)) {
      if (_ticker.isActive) _ticker.stop();
      _drop.settle();
      _shownness.removeWhere((k, _) => k != _face);
      if (_face != null) _shownness[_face!] = 1;
    } else if (!_ticker.isActive) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    final dt = math.min(0.05, (now - _last).inMicroseconds / 1e6);
    _last = now;
    setState(() {
      for (var left = dt; left > 0; left -= 0.004) {
        _drop.step(math.min(0.004, left));
      }
      var moving = _drop.moving;
      if (!moving) _drop.settle();
      // 내용은 방울이 거의 다 퍼진 뒤 나타나고, 떠날 때는 먼저 사라진다
      for (final k in [..._shownness.keys]) {
        final to = k == _face && _drop.roomy ? 1.0 : 0.0;
        var o = _shownness[k]!;
        o += (to - o) * (1 - math.exp(-dt * (to > 0 ? 13 : 30)));
        if ((to - o).abs() < 0.01) {
          o = to;
        } else {
          moving = true;
        }
        _shownness[k] = o;
        // 다 사라진 창의 내용은 걷는다 — 다시 열면 새로 불러온다
        if (o == 0 && k != _face) _shownness.remove(k);
      }
      if (!moving) _ticker.stop();
    });
  }

  void _press(int i) {
    if (MediaQuery.disableAnimationsOf(context)) return;
    _drop.pressed = i;
    _run();
  }

  void _onPanelSize(TopPanel p, Size s) {
    if (!mounted || _heights[p] == s.height) return;
    _heights[p] = s.height;
    if (p == widget.open) setState(_apply);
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
      final centers = _centers(width);
      _drop.resize(centers, width);
      if (!_ticker.isActive) _drop.settle();
      final maxPanel = math.max(
        240.0,
        box.maxHeight - kTopBarTop - kDropTop - widget.panelBottom,
      );
      final body = _drop.body;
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
                    child: CustomPaint(painter: _InkPainter(_drop.paths())),
                  ),
                ),
                for (final p in TopPanel.values)
                  Positioned(
                    // 보이는 원은 40, 누르는 곳은 44
                    left: centers[p.index] - 22,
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
                    left: kDropEdge,
                    right: kDropEdge,
                    top: kDropTop,
                    height: kTopStripHeight,
                    child: _reveal(
                      _shownness[_strip] ?? 0,
                      _showStrip,
                      centers[TopPanel.room.index],
                      widget.strip,
                    ),
                  ),
                for (final p in TopPanel.values)
                  if (_shownness[p] case final o?)
                    Positioned(
                      key: ValueKey('top_panel_${p.name}'),
                      left: kDropEdge,
                      right: kDropEdge,
                      top: kDropTop,
                      child: _reveal(
                        o,
                        widget.open == p,
                        centers[p.index],
                        ClipRRect(
                          // 창보다 방울이 작은 동안 글자가 밖으로 새지 않게
                          clipper: _BodyClip(body, width),
                          child: _MeasureSize(
                            onChange: (s) => _onPanelSize(p, s),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(maxHeight: maxPanel),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                excludeFromSemantics: true,
                                onTap: () {}, // 창 빈 곳을 눌러도 닫히지 않게
                                child: Material(
                                  type: MaterialType.transparency,
                                  child: widget.panelBuilder(context, p),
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

  /// 아이콘 쪽에서 흐릿하게 떠올라 또렷해진다.
  Widget _reveal(double o, bool live, double iconX, Widget child) =>
      IgnorePointer(
        ignoring: !live,
        child: ExcludeSemantics(
          excluding: !live,
          child: Opacity(
            opacity: o,
            child: Transform.scale(
              scale: 0.92 + 0.08 * o,
              alignment: Alignment.topLeft,
              origin: Offset(iconX - kDropEdge, 0),
              child: ImageFiltered(
                enabled: o > 0 && o < 1,
                imageFilter: ImageFilter.blur(
                  sigmaX: (1 - o) * 7,
                  sigmaY: (1 - o) * 7,
                  tileMode: TileMode.decal,
                ),
                child: child,
              ),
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
      child: _DropButton(
        key: ValueKey('top_${p.name}'),
        scale: _drop.iconScale(p.index),
        onPress: (down) => _press(down ? p.index : -1),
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

/// 손을 대는 순간 방울(아이콘 원)과 함께 눌리는 버튼.
class _DropButton extends StatelessWidget {
  final double scale;
  final ValueChanged<bool> onPress;
  final VoidCallback onTap;
  final Widget child;
  const _DropButton({
    super.key,
    required this.scale,
    required this.onPress,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (_) => onPress(true),
    onPointerUp: (_) => onPress(false),
    onPointerCancel: (_) => onPress(false),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Transform.scale(scale: scale, child: child),
    ),
  );
}

class _BodyClip extends CustomClipper<RRect> {
  final DropBody? body;
  final double width;
  const _BodyClip(this.body, this.width);

  @override
  RRect getClip(Size size) {
    final b = body;
    final box = Offset.zero & size;
    return RRect.fromRectAndRadius(
      b == null
          ? box
          : Rect.fromLTRB(
              math.max(0, b.l - kDropEdge),
              0,
              math.min(size.width, b.r - kDropEdge),
              math.min(size.height, b.b - kDropTop),
            ),
      const Radius.circular(kDropCorner),
    );
  }

  @override
  bool shouldReclip(_BodyClip old) => true;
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
