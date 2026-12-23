// place_route.dart — 내 장소의 실제 경로. 서버 placeRoute(카카오 경로 API)에서 받는다.
// 웹 js/places-map.js loadPlaceRoute 와 같은 동작. 카카오 정책상 받은 경로를 저장해 두고 다시 쓰지 않는다.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import 'data_repository.dart';
import 'my_places.dart';

class RouteSeg {
  final String kind; // walk · bike · car · bus · subway · straight
  final List<LatLng> path;
  const RouteSeg(this.kind, this.path);
}

class PlaceRoute {
  final double seconds;
  final List<RouteSeg> segs;

  /// 실제 길을 못 받아 직선으로 어림한 것.
  final bool straight;
  const PlaceRoute(this.seconds, this.segs, {this.straight = false});

  /// 서버가 준 모양이 다르면 null.
  static PlaceRoute? parse(Object? d) {
    if (d is! Map || d['seconds'] is! num || d['segs'] is! List) return null;
    final segs = <RouteSeg>[
      for (final s in d['segs'] as List)
        if (s is Map && s['path'] is List)
          RouteSeg('${s['kind']}', [
            for (final p in s['path'] as List)
              if (p case [final num lng, final num lat])
                (lat: lat.toDouble(), lng: lng.toDouble()),
          ]),
    ];
    if (segs.every((s) => s.path.length < 2)) return null;
    return PlaceRoute((d['seconds'] as num).toDouble(), segs);
  }

  static PlaceRoute estimate(List<LatLng> stops, PlaceMode mode) {
    var min = 0.0;
    for (var i = 1; i < stops.length; i++) {
      min += placeMinutes(stops[i - 1], stops[i], mode);
    }
    return PlaceRoute(min * 60, [RouteSeg('straight', stops)], straight: true);
  }
}

/// 못 받으면(한도 초과·끊김) null. 이름과 주소는 보내지 않는다.
Future<PlaceRoute?> loadPlaceRoute(
  LatLng from,
  LatLng to,
  PlaceMode mode, {
  LatLng? via,
}) async {
  Map<String, double> at(LatLng p) => {'lat': p.lat, 'lng': p.lng};
  try {
    await DataRepository().ensureUid();
    final res = await FirebaseFunctions.instance
        .httpsCallable(
          'placeRoute',
          options: HttpsCallableOptions(timeout: const Duration(seconds: 15)),
        )
        .call<Object?>({
          'from': at(from),
          'to': at(to),
          if (via != null) 'via': at(via),
          'mode': mode.name,
        });
    return PlaceRoute.parse(res.data);
  } catch (e) {
    debugPrint('place route: ${e.runtimeType}');
    return null;
  }
}
