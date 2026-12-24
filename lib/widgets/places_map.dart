// places_map.dart — 내 장소 지도에 그리기: 경로선 · 들를 곳 핀(고른 곳만 진하게) · 출발/도착 이름표.
// 무엇을 보일지는 screens/places_map_screen.dart 가 정하고, 여기는 그리기만 한다(웹 js/places-map.js).
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import '../services/my_places.dart';
import '../services/place_route.dart';
import '../theme.dart';

typedef PlacePin = ({
  String id,
  String name,
  String text,
  bool late, // 늦는 곳은 시간표 글자가 붉다
  LatLng at,
});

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
  final double bottomInset; // 시트의 둥근 모서리가 덮는 높이
  const PlacesMap({
    super.key,
    required this.scene,
    required this.onPick,
    this.bottomInset = 0,
  });

  @override
  State<PlacesMap> createState() => _PlacesMapState();
}

class _PlacesMapState extends State<PlacesMap> {
  static const _pinAsset = AssetImage('assets/markers/marker_brown.png');
  static final _paleIcon = NOverlayImage.fromAssetImage(
    'assets/markers/marker_brown_light.png',
  );
  static const _pinSize = Size(32, 42);
  static const _timeSize = Size(66, 74); // 시간표 + 아래로 핀 자리
  static const _tagSize = Size(180, 90);

  NaverMapController? _map;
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

  /// 출발·도착 이름표.
  Future<NOverlayImage> _endTag(String name) async =>
      _tags['e$name'] ??= await _image(
        Center(child: _Tag(name, NurungjiColors.light, NurungjiColors.yellow)),
        _tagSize,
      );

  /// 고른 곳: 이름표를 얹은 진한 핀.
  Future<NOverlayImage> _chosenPin(String name) async {
    if (_tags['o$name'] case final hit?) return hit;
    // 그림이 덜 읽힌 채 찍히면 핀이 빈칸이 된다
    await precacheImage(_pinAsset, context);
    return _tags['o$name'] = await _image(
      Column(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          _Tag(name, Colors.white, NurungjiColors.dark),
          const SizedBox(height: 2),
          const Image(image: _pinAsset, width: 43, height: 57),
        ],
      ),
      _tagSize,
    );
  }

  /// 연한 핀 위의 시간표. 아래 핀 자리는 비워 둔다. 같은 글은 한 번만 그린다.
  Future<NOverlayImage> _time(String text, {required bool late}) async =>
      _tags['p$text'] ??= await _image(
        Align(
          alignment: Alignment.topCenter,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: _Tag(
              text,
              Colors.white,
              const Color(0x1F5D4037),
              ink: late ? NurungjiColors.urgentInk : NurungjiColors.dark,
            ),
          ),
        ),
        _timeSize,
      );

  static NLatLng _at(LatLng p) => NLatLng(p.lat, p.lng);

  Future<void> _draw(PlacesScene s) async {
    final map = _map;
    if (map == null) return;
    final overlays = <NAddableOverlay>{};

    // 핀은 늘 보이고, 시간표는 겹치면 숨는다: 고른 곳 → 출발·도착 → 가까운 곳 순서로 자리를 갖는다.
    // 지도를 당겨 자리가 나면 네이버 지도가 알아서 다시 보인다.
    for (final (i, p) in s.pins.indexed) {
      if (!mounted) return;
      final on = p.id == s.chosen;
      overlays.add(
        NMarker(
            id: 'pl_pin_${p.id}',
            position: _at(p.at),
            icon: on ? await _chosenPin(p.name) : _paleIcon,
            size: on ? _tagSize : _pinSize,
            anchor: const NPoint(0.5, 0.95), // 그림에서 핀 끝
            isForceShowIcon: true,
            isHideCollidedMarkers: on,
          )
          ..setZIndex(on ? 3000 : 0)
          ..setOnTapListener((_) => widget.onPick(p.id)),
      );
      if (on || !mounted) continue;
      overlays.add(
        NMarker(
            id: 'pl_time_${p.id}',
            position: _at(p.at),
            icon: await _time(p.text, late: p.late),
            size: _timeSize,
            anchor: const NPoint(0.5, 0.97),
            isHideCollidedMarkers: true,
          )
          ..setZIndex(1000 - i)
          ..setOnTapListener((_) => widget.onPick(p.id)),
      );
    }
    for (final (i, p) in s.ends.indexed) {
      if (!mounted) return;
      overlays.add(
        NMarker(
          id: 'pl_end_$i',
          position: _at(p.at),
          icon: await _endTag(p.name),
          size: _tagSize,
          anchor: const NPoint(0.5, 0.5),
          isForceShowIcon: true,
        )..setZIndex(2000),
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
                  color: NurungjiColors.dark,
                  width: 5,
                  lineCap: NLineCap.round,
                  pattern: const [1, 9],
                )
              : NPathOverlay(
                  id: 'pl_line_$i',
                  coords: coords,
                  color: NurungjiColors.dark,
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
          padding: EdgeInsets.fromLTRB(
            50,
            MediaQuery.paddingOf(context).top + 130, // 위쪽 줄 + 핀 이름표
            50,
            widget.bottomInset + 30,
          ),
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
      logoMargin: EdgeInsets.only(left: 12, bottom: widget.bottomInset + 8),
    ),
    onMapReady: (c) {
      _map = c;
      _queue();
    },
  );
}

/// 지도 위 이름표. 팀 이름표와 같은 알약에 테두리 색만 다르다.
class _Tag extends StatelessWidget {
  final String text;
  final Color fill;
  final Color line;
  final Color ink;
  const _Tag(this.text, this.fill, this.line, {this.ink = NurungjiColors.dark});

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(999),
      border: Border.all(color: line, width: 2),
    ),
    child: Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 13,
        fontWeight: FontWeight.w800,
        color: ink,
      ),
    ),
  );
}
