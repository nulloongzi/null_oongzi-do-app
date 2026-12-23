// place_search.dart — 내 장소 주소·장소 찾기. 서버 searchPlaces(카카오 로컬 검색)가 고를 목록을 준다.
// 웹은 카카오 지도 SDK 로 같은 목록을 만든다(웹 js/places.js placeHits). 찾은 말은 저장하지 않는다.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import 'data_repository.dart';
import 'geocoding_service.dart';
import 'my_places.dart';

/// 지도에서 확인할 한 자리.
class PlaceSpot {
  final String name; // 건물·역 이름. 없으면 ''
  final String road;
  final String jibun;
  final LatLng at;
  const PlaceSpot({
    this.name = '',
    this.road = '',
    this.jibun = '',
    required this.at,
  });

  String get address => road.isNotEmpty ? road : jibun;
  String get title => name.isNotEmpty ? name : address;

  /// 장소에 적어 둘 주소 한 줄.
  String get line => [name, address].where((s) => s.isNotEmpty).join(' · ');

  static PlaceSpot? parse(Object? j) {
    if (j is! Map) return null;
    final (lat, lng) = (j['lat'], j['lng']);
    if (lat is! num || lng is! num) return null;
    String s(String k) => j[k] is String ? j[k] as String : '';
    final spot = PlaceSpot(
      name: s('name'),
      road: s('road'),
      jibun: s('jibun'),
      at: (lat: lat.toDouble(), lng: lng.toDouble()),
    );
    return spot.title.isEmpty ? null : spot;
  }
}

/// 찾은 목록. 없으면 [], 검색이 안 되면 null.
Future<List<PlaceSpot>?> searchPlaces(String query) async {
  try {
    await DataRepository().ensureUid(); // 함수는 로그인이 필요해 익명으로라도 확보한다
    final res = await FirebaseFunctions.instance
        .httpsCallable('searchPlaces')
        .call({'query': query});
    final items = (res.data as Map)['items'] as List;
    return items.map(PlaceSpot.parse).nonNulls.toList();
  } catch (e) {
    debugPrint('places search: ${e.runtimeType}');
    return null;
  }
}

/// 지도에서 옮긴 자리의 주소. 못 찾으면 null.
Future<String?> addressAt(LatLng at) async {
  try {
    await DataRepository().ensureUid();
  } catch (e) {
    debugPrint('places anon: ${e.runtimeType}');
    return null;
  }
  return GeocodingService.reverseGeocode(at.lat, at.lng);
}
