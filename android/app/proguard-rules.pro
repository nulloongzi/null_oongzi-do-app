# 누룽지도 릴리즈 R8(코드 축소·난독화) 규칙.
# Flutter 엔진/임베딩 규칙은 Flutter Gradle 플러그인이 자동으로 넣는다.
# 각 SDK 의 AAR 안에 든 consumer 규칙(Firebase, Google Play services, Facebook,
# OkHttp 등)도 자동으로 합쳐진다. 여기에는 그걸로 부족한 것만 적는다.
#
# 빌드 후 build/app/outputs/mapping/release/mapping.txt 가 생긴다 —
# Play Console 에 올려야 비정상 종료 기록의 스택이 읽힌다(release-aab.yml 이 함께 올린다).
# 문제가 생기면 그 SDK 줄만 넓히고, 전체를 끄지 말 것(Play DEX 난독화 경고, 기한 2027-02).

# 스택 추적에 줄 번호를 남기고 원래 파일 이름은 감춘다.
-keepattributes SourceFile,LineNumberTable
-renamesourcefileattribute SourceFile

# 리플렉션·JSON 변환이 쓰는 제네릭·어노테이션 정보.
-keepattributes Signature,InnerClasses,EnclosingMethod,*Annotation*

# ── 네이버 지도 (flutter_naver_map → com.naver.maps:map-sdk) ──────────────
# 지도 엔진이 네이티브(.so)에서 자바 메서드를 이름으로 부른다 — 이름이 바뀌면 지도가 안 뜬다.
-keep class com.naver.maps.** { *; }
-dontwarn com.naver.maps.**
-keep class dev.note11.flutter_naver_map.** { *; }

# ── 네이버 로그인 (flutter_naver_login → com.navercorp.nid:oauth) ─────────
# AAR 에 consumer 규칙이 없다. 토큰·프로필 응답을 Retrofit/JSON 변환기가 리플렉션으로 채운다.
-keep class com.navercorp.nid.** { *; }
-keep class com.nhn.android.oauth.** { *; }
-dontwarn com.navercorp.nid.**
-keep class com.example.flutter_naver_login.** { *; }

# Retrofit (네이버 로그인 SDK 가 씀) — R8 전체 모드에서 제네릭 반환형이 지워지지 않게.
-keep,allowobfuscation,allowshrinking interface retrofit2.Call
-keep,allowobfuscation,allowshrinking class retrofit2.Response
-keep,allowobfuscation,allowshrinking class kotlin.coroutines.Continuation
-keepclassmembers,allowshrinking,allowobfuscation interface * {
    @retrofit2.http.* <methods>;
}
-dontwarn retrofit2.**
-dontwarn javax.annotation.**
-dontwarn org.codehaus.mojo.animal_sniffer.**

# ── 카카오 로그인·공유 (kakao_flutter_sdk) ────────────────────────────────
# 플러그인이 액티비티를 Class.forName 으로 찾는다.
-keep class com.kakao.sdk.flutter.** { *; }

# ── 인스타 스토리 공유 (appinio_social_share → Facebook share SDK) ────────
-keep class com.appinio.socialshare.** { *; }
-dontwarn com.facebook.**

# ── 갤러리 저장 (gal → Apache Commons Imaging) ───────────────────────────
# 데스크톱 자바(java.awt, javax.imageio) 참조는 안드로이드에서 안 쓰는 경로다.
-dontwarn java.awt.**
-dontwarn javax.imageio.**
-dontwarn org.apache.commons.imaging.**

# ── Flutter 지연 로딩 컴포넌트(안 씀) — Play Core 가 없어서 나는 경고만 끈다 ──
-dontwarn com.google.android.play.core.**
