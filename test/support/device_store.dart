// 내 장소가 쓰는 기기 저장소 두 곳(지금 파일 · 2.17.0 의 예전 자리)을 메모리로 바꾼다.
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void emptyDevice([Map<String, Object> values = const {}]) {
  SharedPreferences.setMockInitialValues({});
  SharedPreferencesAsyncPlatform.instance =
      InMemorySharedPreferencesAsync.withData(values);
}
