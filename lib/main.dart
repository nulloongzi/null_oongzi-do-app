// main.dart — 네이티브 재작성 진입점.
// 게스트 모드(웹 패리티 A1): 열람은 무로그인, 등록/찜/프로필 등 액션 시점에 로그인 유도.
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart';
import 'firebase_options.dart';
import 'theme.dart';
import 'services/analytics.dart';
import 'services/deep_link_service.dart' show kCaptureMode;
import 'services/i18n.dart';
import 'screens/map_screen.dart';
import 'widgets/keyboard_inset_guard.dart';

// ⚠️ 네이버 클라우드 '지도(Mobile Dynamic Map)' Client ID — console.ncloud.com 발급 후 교체.
// placeholder면 지도가 인증 실패로 안 뜸(카운트·상세 등 나머지는 정상 동작).
const String kNaverMapClientId = 't4mzao93mh';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // 카카오 SDK(공유 리치카드 + 로그인 공용) — 네이티브 앱 키(콘솔에 패키지명+키해시 등록 필요)
  KakaoSdk.init(nativeAppKey: '24e0161dd5945250b37e5ec7fbdf8363');
  await initLang();
  // integration_test(e2e)가 에뮬레이터 연결을 위해 Firebase를 먼저 초기화하므로 중복 init 가드.
  if (Firebase.apps.isEmpty) {
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }
  // 캡처(스토어 스샷·영상) 빌드는 실사용이 아니다 — 디버그 빌드는 매니페스트에서 이미 꺼져 있다.
  if (kCaptureMode) await Track.disable();
  Track.userProp('ui_lang', appLang.value);
  await FlutterNaverMap().init(
    clientId: kNaverMapClientId,
    onAuthFailed: (ex) => debugPrint('네이버지도 인증 실패: $ex'),
  );
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    // appLang 변경 시 앱 전체 리빌드 → t()가 새 언어로 재평가됨.
    return ValueListenableBuilder<String>(
      valueListenable: appLang,
      builder: (_, _, _) => MaterialApp(
        title: '누룽지도',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        // 기본 위젯 글자(날짜·시간 선택 창의 '취소'·'확인', 요일·월 이름 등)도 앱 언어를 따른다.
        locale: Locale(appLang.value),
        supportedLocales: const [Locale('ko'), Locale('en')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        builder: (_, child) => KeyboardInsetGuard(child: child!),
        home: const MapScreen(), // 게스트도 바로 지도(웹과 동일)
      ),
    );
  }
}
