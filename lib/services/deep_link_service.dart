// deep_link_service.dart — 딥링크(?club=ID / ?spot=ID) 수신. 웹 deep_link 처리 포팅.
// 콜드스타트 초기 링크 + 실행 중 스트림 둘 다 처리. 미검증 도메인이면 안 열려 웹 폴백(안전).
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'friends_service.dart' show normalizeInviteCode;

class DeepLink {
  final String kind; // 'club' | 'spot' | 'invite' | 'near' | 'capture'
  final String id; //   club/spot id, near 는 '위도,경도', capture 는 명령(map/filter/…)
  final String? lang; // capture 시 강제 언어(ko/en)
  const DeepLink(this.kind, this.id, {this.lang});
}

/// URI 쿼리에서 club/spot id 또는 capture 명령 추출. 없으면 null.
/// `?capture=<cmd>&lang=ko` 는 마케팅 자산 자동 캡처 전용(앱은 kCaptureMode 빌드에서만 반응).
///
/// 캡처 빌드 플래그. 등록 폼·지도 피커·인증 신청도 시연에 참여하므로 화면 파일이
/// 아니라 여기(딥링크 도메인)에 둔다 — 화면들이 map_screen 을 import 하면 순환이 된다.
const bool kCaptureMode = bool.fromEnvironment('CAPTURE_MODE');
DeepLink? parseDeepLink(Uri uri) {
  final cap = uri.queryParameters['capture'];
  if (cap != null && cap.trim().isNotEmpty) {
    return DeepLink('capture', cap.trim(), lang: uri.queryParameters['lang']);
  }
  final club = uri.queryParameters['club'];
  if (club != null && club.trim().isNotEmpty) {
    return DeepLink('club', club.trim());
  }
  final spot = uri.queryParameters['spot'];
  if (spot != null && spot.trim().isNotEmpty) {
    return DeepLink('spot', spot.trim());
  }
  // 새 동네 알림(NearAlert.kt)을 눌렀을 때: 여러 팀이면 그 둘레의 지도
  final near = uri.queryParameters['near'];
  if (near != null && parseLatLng(near) != null) return DeepLink('near', near);
  // 밥친구 초대 링크: 형식이 맞는 코드만(웹 friends.js normalizeCode 와 같은 규칙)
  final invite = normalizeInviteCode(uri.queryParameters['invite']);
  if (invite.isNotEmpty) return DeepLink('invite', invite);
  return null;
}

/// '위도,경도' → 좌표. 모양이 다르거나 범위를 벗어나면 null.
({double lat, double lng})? parseLatLng(String s) {
  final p = s.split(',').map(double.tryParse).toList();
  if (p.length != 2) return null;
  final (lat, lng) = (p[0], p[1]);
  if (lat == null || lng == null || !(lat.abs() <= 90 && lng.abs() <= 180)) {
    return null;
  }
  return (lat: lat, lng: lng);
}

class DeepLinkService {
  final AppLinks _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;

  /// 콜드스타트 초기 링크 + 이후 스트림을 onLink로 전달.
  Future<void> start(void Function(DeepLink) onLink) async {
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) {
        final d = parseDeepLink(initial);
        if (d != null) onLink(d);
      }
    } catch (_) {}
    _sub = _appLinks.uriLinkStream.listen((uri) {
      final d = parseDeepLink(uri);
      if (d != null) onLink(d);
    }, onError: (_) {});
  }

  void dispose() {
    _sub?.cancel();
  }
}
