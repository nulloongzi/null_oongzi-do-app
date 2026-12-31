// 핀 위치의 주소 읽기. 2026-12-31: 로그인 전에 고른 핀은 서버가 거절해 주소 자리에
// '지도에서 선택된 위치'가 저장됐다(PVC 부천).
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nulloongzido/services/data_repository.dart';
import 'package:nulloongzido/services/geocoding_service.dart';

void main() {
  late MockFirebaseAuth auth;
  late List<String> asked;
  late List<Object?> answers; // Exception 이면 던진다
  final (keepRepo, keepAsk) = (GeocodingService.repo, GeocodingService.ask);

  setUp(() {
    auth = MockFirebaseAuth();
    asked = [];
    GeocodingService.repo = () =>
        DataRepository(db: FakeFirebaseFirestore(), auth: auth);
    GeocodingService.ask = (name, args) async {
      // 서버와 같이 로그인을 요구한다
      if (auth.currentUser == null) throw Exception('unauthenticated');
      asked.add(name);
      final a = answers.removeAt(0);
      if (a is Exception) throw a;
      return a;
    };
  });
  tearDown(() {
    GeocodingService.repo = keepRepo;
    GeocodingService.ask = keepAsk;
  });

  test('로그인 전에도 핀의 주소를 읽는다', () async {
    answers = [
      {'address': '경기 부천시 원미구 계남로 268'},
    ];
    expect(auth.currentUser, isNull);
    expect(
      await GeocodingService.reverseGeocode(37.505, 126.778),
      '경기 부천시 원미구 계남로 268',
    );
    expect(auth.currentUser!.isAnonymous, isTrue);
  });

  test('로그인 전에도 주소로 자리를 찾는다', () async {
    answers = [
      {'lat': 37.5, 'lng': 127, 'roadAddress': '서울', 'source': 'address'},
    ];
    expect((await GeocodingService.geocode('서울'))?.lng, 127.0);
  });

  test('오류면 한 번 더 묻고, 주소가 없는 자리면 다시 묻지 않는다', () async {
    answers = [
      Exception('unavailable'),
      {'address': '대구 서구 달서로26길 25'},
    ];
    expect(await GeocodingService.reverseGeocode(35.8, 128.5), isNotNull);
    answers = [Exception('x'), Exception('x')];
    expect(await GeocodingService.reverseGeocode(35.8, 128.5), isNull);
    asked.clear();
    answers = [
      {'address': null},
    ];
    expect(await GeocodingService.reverseGeocode(37.2, 125.9), isNull);
    expect(asked, ['reverseGeocode']);
  });

  test('예전 문구는 주소가 아니다', () {
    expect(isPinPlaceholder('지도에서 선택된 위치'), isTrue);
    expect(isPinPlaceholder(' Location picked on map '), isTrue);
    expect(isPinPlaceholder('서울 광진구'), isFalse);
    expect(isPinPlaceholder(null), isFalse);
  });
}
