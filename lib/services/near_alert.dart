// near_alert.dart — 새 동네 알림: 팀이 있는 동네에 머물면 휴대폰이 먼저 알려 준다(안드로이드만).
// 구역 감지와 알림은 네이티브(NearAlert.kt)가 하고, 여기서는 장소 목록과 문구를 넘긴다.
// 위치는 휴대폰 안에서만 쓴다 — 이 파일도 위치를 받지 않는다.
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import 'analytics.dart';
import 'i18n.dart';

const kNearRadiusM = 5000;

/// 머무는 시간(분). 심사용 영상을 찍을 때만 `--dart-define=NEAR_DWELL_MIN=1` 로 줄인다.
const kNearDwellMin = int.fromEnvironment('NEAR_DWELL_MIN', defaultValue: 30);

enum NearAlertState {
  off,
  on,

  /// 켜 두었지만 휴대폰 설정에서 위치나 알림이 막혀 있다.
  blocked,
}

enum NearAlertResult { on, denied, error }

/// 네이티브에 넘기는 설정. 같은 목록이면 늘 같은 글자가 나와야 한다 —
/// 글자가 바뀌면 구역을 새로 걸고 머문 시간을 처음부터 센다. 그래서 id 순으로 늘어놓는다.
String nearAlertConfig(List<Club> clubs, List<PickupSpot> spots) {
  final places = [
    for (final c in clubs)
      // 쉬는 팀은 알리지 않는다
      if (c.lat != null && c.lng != null && c.dataStatus != 'dormant')
        {'key': 'club:${c.id}', 'name': c.name, 'lat': c.lat, 'lng': c.lng},
    for (final s in spots)
      if (s.lat != null && s.lng != null)
        {'key': 'spot:${s.id}', 'name': s.title, 'lat': s.lat, 'lng': s.lng},
  ]..sort((a, b) => (a['key']! as String).compareTo(b['key']! as String));
  return jsonEncode({
    'radius': kNearRadiusM,
    'dwellMs': kNearDwellMin * 60 * 1000,
    'texts': {
      'channel': t('na_title'),
      'title': t('na_notice_title'),
      'one': t('na_notice_one'),
      'many': t('na_notice_many'),
      'off': t('na_turn_off'),
    },
    'places': places,
  });
}

class NearAlertService {
  /// DI 시임 — 테스트에서 권한 창을 대신한다.
  NearAlertService({Future<bool> Function(Permission)? ask})
    : _ask = ask ?? _request;

  final Future<bool> Function(Permission) _ask;

  static const channel = MethodChannel('nulloongzido/near_alert');

  static bool get supported => defaultTargetPlatform == TargetPlatform.android;

  static Future<bool> _request(Permission p) async =>
      (await p.request()).isGranted;

  Future<NearAlertState> state() async {
    try {
      final m = await channel.invokeMapMethod<String, bool>('state');
      if (m?['on'] != true) return NearAlertState.off;
      return m!['location'] == true && m['notify'] == true
          ? NearAlertState.on
          : NearAlertState.blocked;
    } catch (e) {
      debugPrint('새 동네 알림 상태 확인 실패: $e');
      return NearAlertState.off;
    }
  }

  /// 사전 안내에 동의한 뒤에만 부른다. 안드로이드 11부터는 '앱 사용 중'을 먼저 받아야
  /// '항상 허용'을 물을 수 있어서 차례로 묻는다.
  Future<NearAlertResult> enable(
    List<Club> clubs,
    List<PickupSpot> spots,
  ) async {
    try {
      for (final p in [
        Permission.location,
        Permission.locationAlways,
        Permission.notification,
      ]) {
        if (!await _ask(p)) return NearAlertResult.denied;
      }
      // '대략적인 위치'만 허용해도 위 셋은 통과한다. 구역 감지는 정확한 위치가 있어야 된다.
      final m = await channel.invokeMapMethod<String, bool>('state');
      // 알림도 앱 전체는 허용이지만 '새 동네 알림'만 꺼 두었을 수 있다.
      if (m?['location'] != true || m?['notify'] != true) {
        return NearAlertResult.denied;
      }
      final ok = await channel.invokeMethod<bool>(
        'enable',
        nearAlertConfig(clubs, spots),
      );
      if (ok != true) return NearAlertResult.error;
      Track.event('near_alert_on');
      return NearAlertResult.on;
    } catch (e) {
      debugPrint('새 동네 알림 켜기 실패: $e');
      return NearAlertResult.error;
    }
  }

  Future<void> disable() async {
    await channel.invokeMethod<void>('disable');
    Track.event('near_alert_off');
  }

  /// 목록을 새로 받을 때마다 넘긴다. 켜 둔 사람에게만 네이티브가 반영한다.
  Future<void> sync(List<Club> clubs, List<PickupSpot> spots) async {
    if (!supported) return;
    try {
      await channel.invokeMethod<void>('sync', nearAlertConfig(clubs, spots));
    } catch (e) {
      debugPrint('새 동네 알림 목록 반영 실패: $e');
    }
  }
}
