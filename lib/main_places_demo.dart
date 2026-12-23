// 확인용: 내 장소 지도를 예시 장소·팀·경로로 연다(병합하지 않는 브랜치).
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import 'main.dart' show kNaverMapClientId;
import 'models/club.dart';
import 'screens/places_map_screen.dart';
import 'services/my_places.dart';
import 'services/place_route.dart';
import 'theme.dart';

const _line = [
  (lat: 37.2659, lng: 127.0001),
  (lat: 37.2917, lng: 127.0480),
  (lat: 37.3135, lng: 127.0800),
  (lat: 37.3383, lng: 127.1030),
  (lat: 37.3595, lng: 127.1052),
  (lat: 37.3948, lng: 127.1112),
  (lat: 37.4470, lng: 127.0555),
  (lat: 37.4684, lng: 127.0390),
  (lat: 37.4979, lng: 127.0276),
];

Club _c(String id, String name, String addr, double lat, double lng) => Club(
  id: id,
  name: name,
  address: addr,
  lat: lat,
  lng: lng,
  schedule: '토 14:00~17:00',
);

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await FlutterNaverMap().init(
    clientId: kNaverMapClientId,
    onAuthFailed: (ex) => debugPrint('DEMO auth $ex'),
  );
  runApp(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      home: PlacesMapScreen(
        data: MyPlaces(
          list: const [
            MyPlace(name: '집', addr: '수원역', at: (lat: 37.2659, lng: 127.0001)),
            MyPlace(name: '회사', addr: '', at: (lat: 37.4979, lng: 127.0276)),
          ],
        ),
        clubs: [
          _c('a', '예시 군포팀', '경기 군포시', 37.35, 126.95),
          _c('b', '예시 용인팀', '경기 용인시', 37.31, 127.10),
          _c('c', '예시 성남팀', '경기 성남시', 37.42, 127.13),
          _c('d', '예시 과천팀', '경기 과천시', 37.43, 127.0),
          _c('e', '예시 안양팀', '경기 안양시', 37.40, 126.95),
          _c('f', '예시 평촌팀', '경기 안양시', 37.39, 126.96),
          _c('g', '예시 인덕원팀', '경기 안양시', 37.405, 126.975),
          _c('h', '예시 의왕팀', '경기 의왕시', 37.38, 126.965),
        ],
        spots: const [],
        center: (lat: 37.4, lng: 127.05),
        loadRoute: (a, b, m, {via}) async => via == null
            ? const PlaceRoute(3720, [
                RouteSeg('walk', [_a, _b]),
                RouteSeg('subway', _line),
              ])
            : PlaceRoute(4980, [
                RouteSeg('bus', [a, (lat: 37.30, lng: 126.97), via]),
                RouteSeg('subway', [via, (lat: 37.43, lng: 126.99), b]),
              ]),
      ),
    ),
  );
}

const _a = (lat: 37.2600, lng: 126.9900);
const _b = (lat: 37.2659, lng: 127.0001);
