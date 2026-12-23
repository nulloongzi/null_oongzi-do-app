// places_map.dart — 내 장소 지도에 그리기: 경로선 · 들를 곳 보라 핀 · 출발/도착 이름표.
// 무엇을 보일지는 screens/places_map_screen.dart 가 정하고, 여기는 그리기만 한다(웹 js/places-map.js).
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import '../services/my_places.dart';
import '../services/place_route.dart';
import '../theme.dart';

typedef PlacePin = ({String id, String name, String text, LatLng at});

/// 지도 한 장면.
class PlacesScene {
  final List<MyPlace> ends;
  final List<PlacePin> pins;
  final String? chosen; // 고른 핀 id
  final PlaceRoute? route;
  final List<LatLng> fit; // 화면에 다 들어와야 하는 점
  const PlacesScene({
    required this.ends,
    required this.pins,
    this.chosen,
    this.route,
    required this.fit,
  });
}

class PlacesMap extends StatefulWidget {
  final PlacesScene scene;
  final ValueChanged<String> onPick;
  const PlacesMap({super.key, required this.scene, required this.onPick});

  @override
  State<PlacesMap> createState() => _PlacesMapState();
}

class _PlacesMapState extends State<PlacesMap> {
  static const _pinSize = Size(30, 40);
  static const _tagSize = Size(180, 90);

  NaverMapController? _map;
  NOverlayImage? _pin;
  final Map<String, NOverlayImage> _tags = {};
  Future<void> _drawing = Future.value();

  @override
  void didUpdateWidget(PlacesMap old) {
    super.didUpdateWidget(old);
    if (!identical(old.scene, widget.scene)) _queue();
  }

  // 앞 장면을 다 그린 뒤 다음을 그린다. 밀린 장면은 마지막 것만
  void _queue() {
    final scene = widget.scene;
    _drawing = _drawing.then((_) async {
      if (!mounted || !identical(scene, widget.scene)) return;
      try {
        await _draw(scene);
      } catch (e) {
        debugPrint('places map: $e');
      }
    });
  }

  Future<NOverlayImage> _image(Widget child, Size size) =>
      NOverlayImage.fromWidget(
        context: context,
        size: size,
        widget: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox.fromSize(size: size, child: child),
        ),
      );

  Future<NOverlayImage> _tag(String name, {required bool pin}) async =>
      _tags['$pin$name'] ??= await _image(
        pin
            ? Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _Tag(name, NurungjiColors.route),
                  const SizedBox(height: 3),
                  const CustomPaint(size: Size(40, 53), painter: _PinPainter()),
                ],
              )
            : Center(child: _Tag(name, NurungjiColors.dark)),
        _tagSize,
      );

  static NLatLng _at(LatLng p) => NLatLng(p.lat, p.lng);

  Future<void> _draw(PlacesScene s) async {
    final map = _map;
    if (map == null) return;
    final overlays = <NAddableOverlay>{};

    final pin = _pin ??= await _image(
      const CustomPaint(painter: _PinPainter()),
      _pinSize,
    );
    for (final p in s.pins) {
      if (!mounted) return;
      final on = p.id == s.chosen;
      final marker = NMarker(
        id: 'pl_pin_${p.id}',
        position: _at(p.at),
        icon: on ? await _tag(p.name, pin: true) : pin,
        size: on ? _tagSize : _pinSize,
        caption: on
            ? null
            : NOverlayCaption(
                text: p.text,
                textSize: 13,
                color: NurungjiColors.route,
              ),
        captionAligns: const [NAlign.top],
      )..setZIndex(on ? 30 : 10);
      marker.setOnTapListener((_) => widget.onPick(p.id));
      overlays.add(marker);
    }
    for (final (i, p) in s.ends.indexed) {
      if (!mounted) return;
      overlays.add(
        NMarker(
          id: 'pl_end_$i',
          position: _at(p.at),
          icon: await _tag(p.name, pin: false),
          size: _tagSize,
          anchor: const NPoint(0.5, 0.5),
        )..setZIndex(20),
      );
    }
    if (s.route case final route?) {
      for (final (i, seg) in route.segs.indexed) {
        final coords = seg.path.map(_at).toList();
        if (coords.toSet().length < 2) continue; // 네이버 지도는 한 점짜리 선을 받지 않는다
        // 대중교통의 걷는 구간과 직선 어림은 점선
        final dotted =
            route.straight || (seg.kind == 'walk' && route.segs.length > 1);
        overlays.add(
          dotted
              ? NPolylineOverlay(
                  id: 'pl_line_$i',
                  coords: coords,
                  color: NurungjiColors.route,
                  width: 5,
                  lineCap: NLineCap.round,
                  pattern: const [1, 9],
                )
              : NPathOverlay(
                  id: 'pl_line_$i',
                  coords: coords,
                  color: NurungjiColors.route,
                  width: 7,
                  outlineColor: Colors.white,
                  outlineWidth: 2,
                ),
        );
      }
    }
    if (!mounted) return;
    await map.clearOverlays();
    await map.addOverlayAll(overlays);
    if (!mounted || s.fit.isEmpty) return;
    final fit = s.fit.map(_at).toList();
    if (fit.toSet().length < 2) {
      await map.updateCamera(
        NCameraUpdate.scrollAndZoomTo(target: fit.first, zoom: 13),
      );
    } else {
      await map.updateCamera(
        NCameraUpdate.fitBounds(
          NLatLngBounds.from(fit),
          padding: const EdgeInsets.fromLTRB(50, 90, 50, 40),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => NaverMap(
    options: NaverMapViewOptions(
      initialCameraPosition: NCameraPosition(
        target: widget.scene.ends.isEmpty
            ? const NLatLng(37.5559, 127.0838)
            : _at(widget.scene.ends.first.at),
        zoom: 11,
      ),
    ),
    onMapReady: (c) {
      _map = c;
      _queue();
    },
  );
}

class _Tag extends StatelessWidget {
  final String text;
  final Color color;
  const _Tag(this.text, this.color);

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: Colors.white, width: 1.5),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: Colors.white,
      ),
    ),
  );
}

/// 웹 places-map.js PIN 과 같은 모양(40×53).
class _PinPainter extends CustomPainter {
  const _PinPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 40, size.height / 53);
    canvas.drawPath(
      Path()
        ..moveTo(20, 0)
        ..cubicTo(9, 0, 0, 9, 0, 20)
        ..cubicTo(0, 34, 20, 53, 20, 53)
        ..cubicTo(20, 53, 40, 34, 40, 20)
        ..cubicTo(40, 9, 31, 0, 20, 0),
      Paint()..color = NurungjiColors.route,
    );
    canvas.drawCircle(const Offset(20, 20), 8, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_PinPainter old) => false;
}
