// deep_link_service.dart — 딥링크(?club=ID / ?spot=ID) 수신. 웹 deep_link 처리 포팅.
// 콜드스타트 초기 링크 + 실행 중 스트림 둘 다 처리. 미검증 도메인이면 안 열려 웹 폴백(안전).
import 'dart:async';
import 'package:app_links/app_links.dart';
import 'friends_service.dart' show normalizeInviteCode;

class DeepLink {
  final String kind; // 'club' | 'spot' | 'invite' | 'near' | 'capture'
  final String
  id; //   club/spot id, near 는 'club:id,spot:id,…', capture 는 명령(map/filter/…)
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
  // 새 동네 알림(NearAlert.kt)을 눌렀을 때: 여러 곳이면 그 목록
  final near = uri.queryParameters['near'];
  if (near != null && parseNearKeys(near).isNotEmpty) {
    return DeepLink('near', near);
  }
  // 밥친구 초대 링크: 형식이 맞는 코드만(웹 friends.js normalizeCode 와 같은 규칙)
  final invite = normalizeInviteCode(uri.queryParameters['invite']);
  if (invite.isNotEmpty) return DeepLink('invite', invite);
  return null;
}

/// 'club:id,spot:id' → 종류와 id. 모양이 다른 것은 버린다.
List<({bool pickup, String id})> parseNearKeys(String s) => [
  for (final m in RegExp(r'(club|spot):([^,]+)').allMatches(s))
    (pickup: m[1] == 'spot', id: m[2]!),
];

class DeepLinkService {
  StreamSubscription<Uri>? _sub;

  /// 앱을 연 링크도 스트림의 첫 소식으로 온다. getInitialLink 까지 읽으면 같은 링크를 두 번 처리한다.
  void start(void Function(DeepLink) onLink) {
    _sub = AppLinks().uriLinkStream.listen((uri) {
      final d = parseDeepLink(uri);
      if (d != null) onLink(d);
    }, onError: (_) {});
  }

  void dispose() {
    _sub?.cancel();
  }
}
