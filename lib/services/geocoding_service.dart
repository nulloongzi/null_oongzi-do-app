// geocoding_service.dart — 주소 → 좌표. 서버 Cloud Function(geocodeAddress) 호출.
// 지도 키는 앱에 없고 함수에만 있음. 실패 시 null → 지도피커 폴백.
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';

import 'data_repository.dart';

/// 예전에 핀 주소를 못 읽었을 때 주소칸에 넣던 문구(웹 isPinPlaceholder).
/// 주소가 아니므로 빈칸으로 본다.
bool isPinPlaceholder(String? address) =>
    const {'지도에서 선택된 위치', 'Location picked on map'}.contains(address?.trim());

class GeoResult {
  final double lat;
  final double lng;
  final String? roadAddress;

  /// 'address' = 주소로 찾음 / 'place' = 장소 이름으로 찾음(서버 폴백).
  /// 'place' 면 사용자가 주소가 아니라 **이름**('석관중')을 친 것이므로,
  /// 호출부는 주소칸을 실제 도로명으로 채워준다.
  final String? source;
  final String? placeName;

  GeoResult(
    this.lat,
    this.lng,
    this.roadAddress, {
    this.source,
    this.placeName,
  });

  bool get matchedByPlaceName => source == 'place';
}

class GeocodingService {
  /// 함수는 로그인이 필요하다. 등록 폼은 로그인 전에도 열리므로 익명으로라도 확보한다 —
  /// 안 하면 로그인 전에 고른 핀의 주소가 늘 비었다(2026-12-31 PVC 부천).
  static Future<Map<String, dynamic>> _call(
    String name,
    Map<String, Object> args,
  ) async {
    await repo().ensureUid();
    return Map<String, dynamic>.from(await ask(name, args) as Map);
  }

  // DI 시임: 테스트에서만 바꾼다.
  @visibleForTesting
  static DataRepository Function() repo = DataRepository.new;
  @visibleForTesting
  static Future<Object?> Function(String name, Map<String, Object> args)
  ask = (name, args) async =>
      (await FirebaseFunctions.instance.httpsCallable(name).call(args)).data;

  /// 성공 시 좌표, 못 찾거나 오류면 null.
  static Future<GeoResult?> geocode(String address) async {
    final q = address.trim();
    if (q.isEmpty) return null;
    try {
      final d = await _call('geocodeAddress', {'address': q});
      final lat = (d['lat'] as num?)?.toDouble();
      final lng = (d['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      return GeoResult(
        lat,
        lng,
        d['roadAddress'] as String?,
        source: d['source'] as String?,
        placeName: d['placeName'] as String?,
      );
    } catch (_) {
      return null;
    }
  }

  /// 좌표 → 주소(도로명 우선, 없으면 지번). 서버 Cloud Function(reverseGeocode) 호출.
  /// 못 찾거나 오류면 null → 호출부는 주소칸을 비워두고 직접 입력에 맡긴다.
  static Future<String?> reverseGeocode(double lat, double lng) async {
    for (var i = 0; i < 2; i++) {
      try {
        final d = await _call('reverseGeocode', {'lat': lat, 'lng': lng});
        final addr = (d['address'] as String?)?.trim() ?? '';
        return addr.isEmpty ? null : addr;
      } catch (e) {
        // 한 번은 다시 묻는다. 좌표는 로그에 남기지 않는다
        debugPrint('reverseGeocode: ${e.runtimeType}');
      }
    }
    return null;
  }
}
