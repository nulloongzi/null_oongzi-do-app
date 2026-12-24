// my_places.dart — 내 장소(집·회사 등)에서 갈 수 있는 팀·픽업 찾기의 계산과 기기 저장.
// 화면은 screens/places_map_screen.dart. 웹 js/places.js 와 같은 식·같은 값이라 함께 고친다
// (test/my_places_test.dart 와 웹 tests/places.test.js 가 같은 표로 검사한다).
//
// 후보는 직선거리로 어림한다: 분 = 준비 + 직선거리 × 우회(1.3) ÷ 속도.
// 고른 한 곳의 실제 경로와 시간은 place_route.dart 가 서버에서 받는다.
// 근거는 웹 저장소 docs/places.md.
import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_android/shared_preferences_android.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import 'my_week.dart';

const _key = 'nulloong_places';

// 다른 설정과 파일을 나눈다: 이 파일만 안드로이드 자동 백업(구글 드라이브)에서 뺀다
// (android res/xml/backup_rules.xml · data_extraction_rules.xml 의 이름과 같아야 한다).
SharedPreferencesAsync _store() => SharedPreferencesAsync(
  options: const SharedPreferencesAsyncAndroidOptions(
    backend: SharedPreferencesAndroidBackendLibrary.SharedPreferences,
    originalSharedPreferencesOptions: AndroidSharedPreferencesStoreOptions(
      fileName: _key,
    ),
  ),
);
const _detour = 1.3;
const _carNearKm = 10.0; // 길 10km 뒤로는 빠른 길을 탄다고 본다

enum PlaceMode {
  walk(prep: 0, kmh: 4.5, kakao: 'walk'),
  bike(prep: 3, kmh: 12, kakao: 'bicycle'),
  pm(prep: 3, kmh: 14, kakao: 'bicycle'), // 카카오맵에 킥보드 길찾기가 없다
  transit(prep: 15, kmh: 24, kakao: 'traffic'),
  car(prep: 7, kmh: 22, farKmh: 40, kakao: 'car');

  final double prep; // 준비(분): 주차·대기·걸어가기
  final double kmh;
  final double? farKmh;
  final String kakao;
  const PlaceMode({
    required this.prep,
    required this.kmh,
    this.farKmh,
    required this.kakao,
  });
}

const kPlaceTimes = [15, 30, 45, 60, 90];
const kPlacesMax = 5;

typedef LatLng = ({double lat, double lng});

class MyPlace {
  final String name;
  final String addr;
  final LatLng at;
  const MyPlace({required this.name, required this.addr, required this.at});

  static MyPlace? fromJson(Object? j) {
    if (j is! Map) return null;
    final (name, lat, lng) = (j['name'], j['lat'], j['lng']);
    if (name is! String || name.isEmpty || lat is! num || lng is! num) {
      return null;
    }
    final addr = j['addr'];
    return MyPlace(
      name: name,
      addr: addr is String ? addr : '',
      at: (lat: lat.toDouble(), lng: lng.toDouble()),
    );
  }

  Map<String, Object> toJson() => {
    'name': name,
    'addr': addr,
    'lat': at.lat,
    'lng': at.lng,
  };
}

/// 기기에 두는 것: 장소, 마지막으로 고른 조건, 내 일정. 서버로 보내지 않는다.
class MyPlaces {
  final List<MyPlace> list;
  PlaceMode mode;
  int minutes;
  MyWeek? me; // 아직 묻지 않았으면 null
  MyPlaces({
    List<MyPlace>? list,
    this.mode = PlaceMode.transit,
    this.minutes = 60,
    this.me,
  }) : list = list ?? [];

  /// 운동할 요일을 정했으면 내 일정으로 찾는다.
  bool get planned => list.isNotEmpty && (me?.play.isNotEmpty ?? false);

  static Future<MyPlaces> load() async {
    Object? d;
    try {
      d = jsonDecode(await _store().getString(_key) ?? await _moveOld());
    } catch (_) {
      // 깨진 값은 처음부터
    }
    if (d is! Map) return MyPlaces();
    final list = d['list'];
    return MyPlaces(
      list: (list is List ? list : const [])
          .map(MyPlace.fromJson)
          .nonNulls
          .take(kPlacesMax)
          .toList(),
      mode: PlaceMode.values.asNameMap()[d['mode']] ?? PlaceMode.transit,
      minutes: kPlaceTimes.contains(d['minutes']) ? d['minutes'] as int : 60,
      me: MyWeek.fromJson(d['me']),
    );
  }

  // 2.17.0(37)은 다른 설정과 한 파일에 두었다
  static Future<String> _moveOld() async {
    final p = await SharedPreferences.getInstance();
    final old = p.getString(_key);
    if (old == null) return 'null';
    await _store().setString(_key, old);
    await p.remove(_key);
    return old;
  }

  /// 계정을 지울 때 이 기기의 장소와 일정도 지운다.
  static Future<void> forget() async {
    try {
      await _store().remove(_key);
      await (await SharedPreferences.getInstance()).remove(_key);
    } catch (_) {
      // 저장소를 못 열면 지울 것도 못 읽는다
    }
  }

  Future<bool> save() async {
    try {
      await _store().setString(
        _key,
        jsonEncode({
          'list': list,
          'mode': mode.name,
          'minutes': minutes,
          'me': me,
        }),
      );
      return true;
    } catch (_) {
      return false;
    }
  }
}

/// 찾은 곳 하나. [club] 과 [spot] 중 하나만 있다.
class PlaceHit {
  final Club? club;
  final PickupSpot? spot;
  final LatLng at;
  final int minutes; // 가는 길이면 들렀다 가느라 더 걸리는 시간
  final PlaceGap? gap; // 내 일정으로 찾았을 때 어느 빈 시간에 가는지
  final PlaceTrip? trip; // 그때의 시각들. 팀이 시간을 안 적었으면 null
  const PlaceHit({
    this.club,
    this.spot,
    required this.at,
    required this.minutes,
    this.gap,
    this.trip,
  });

  bool get late => trip != null && trip!.spare < 0;

  /// 실제 길을 받은 뒤의 시각으로 바꾼 것.
  PlaceHit withTrip(PlaceTrip trip) => PlaceHit(
    club: club,
    spot: spot,
    at: at,
    minutes: minutes,
    gap: gap,
    trip: trip,
  );

  String get id => club?.id ?? spot!.id;
  String get name => club?.name ?? spot!.title;
  String? get address => club != null ? club!.address : spot!.address;
  String get when => club != null ? club!.schedule ?? '' : _spotWhen(spot!);
}

String _spotWhen(PickupSpot s) =>
    (s.schedule ?? '').isNotEmpty ? s.schedule! : s.scheduleText ?? '';

double placeKm(LatLng a, LatLng b) {
  const r = math.pi / 180;
  final h =
      math.pow(math.sin((b.lat - a.lat) * r / 2), 2) +
      math.cos(a.lat * r) *
          math.cos(b.lat * r) *
          math.pow(math.sin((b.lng - a.lng) * r / 2), 2);
  return 12742 * math.asin(math.sqrt(h));
}

double placeMinutes(LatLng a, LatLng b, PlaceMode m) {
  final road = placeKm(a, b) * _detour;
  final near = m.farKmh == null ? road : math.min(road, _carNearKm);
  return m.prep + near / m.kmh * 60 + (road - near) / (m.farKmh ?? m.kmh) * 60;
}

// 요일 규칙은 지도 필터(club_filter.dart)와 같다: 글자에 그 요일이 있거나 '매일'
bool _playsOn(String when, String? day) {
  if (day == null) return true;
  final text = when.replaceAll('요일', '');
  return text.contains('매일') || text.contains(day);
}

/// 가까운 순. 시간 안에 없으면 within=false 와 함께 가장 가까운 3곳.
({List<PlaceHit> items, bool within}) findFromPlace(
  List<Club> clubs,
  List<PickupSpot> spots, {
  required LatLng from,
  LatLng? to, // 있으면 '가는 길'
  required PlaceMode mode,
  required int minutes,
  String? day,
}) {
  final direct = to == null ? 0.0 : placeMinutes(from, to, mode);
  int cost(LatLng at) {
    var min = placeMinutes(from, at, mode);
    if (to != null) min += placeMinutes(at, to, mode) - direct;
    return math.max(1, min.round());
  }

  final all = <PlaceHit>[
    for (final c in clubs)
      if ((c.lat, c.lng) case (
        final lat?,
        final lng?,
      ) when _playsOn(c.schedule ?? '', day))
        PlaceHit(
          club: c,
          at: (lat: lat, lng: lng),
          minutes: cost((lat: lat, lng: lng)),
        ),
    for (final s in spots)
      if ((s.lat, s.lng) case (
        final lat?,
        final lng?,
      ) when _playsOn(_spotWhen(s), day))
        PlaceHit(
          spot: s,
          at: (lat: lat, lng: lng),
          minutes: cost((lat: lat, lng: lng)),
        ),
  ]..sort((a, b) => a.minutes.compareTo(b.minutes));
  final hit = all.where((x) => x.minutes <= minutes).toList();
  return (
    items: hit.isEmpty ? all.take(3).toList() : hit,
    within: hit.isNotEmpty,
  );
}

/// 카카오맵 길찾기. 장소 이름('집')은 넘기지 않는다.
/// [to] 가 있으면 [hit] 를 들러 간다. 대중교통은 경유지를 못 받아 들를 곳까지만 연다.
Uri placeRouteUrl(
  LatLng from,
  PlaceHit hit,
  PlaceMode mode, {
  required String fromLabel,
  required String toLabel,
  LatLng? to,
}) {
  String point(String name, LatLng p) =>
      '${Uri.encodeComponent(name.replaceAll(RegExp('[,/]'), ' '))},${p.lat},${p.lng}';
  return Uri.parse(
    [
      'https://map.kakao.com/link/by/${mode.kakao}',
      point(fromLabel, from),
      point(hit.name, hit.at),
      if (to != null && mode != PlaceMode.transit) point(toLabel, to),
    ].join('/'),
  );
}
