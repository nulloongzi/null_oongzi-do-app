// support_service.dart — 고객센터: 내가 보낸 신고·문의의 접수증, 답글 조회, 답글 푸시.
// 웹 js/support-receipts.js · js/support-push.js 포팅. 서버는 mySupport · supportPush(웹 functions/).
//
// 로그인 없이 보낸 글은 익명 uid 에 묶이는데, 나중에 로그인하면 그 uid 를 잃는다. 그래서 보낼 때
// {id, uid} 를 기기에 남긴다. 로그인하고 보낸 글은 계정으로 찾으므로 uid 를 남기지 않는다.
import 'dart:convert';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'analytics.dart';
import 'i18n.dart';

/// 고객센터 목록 한 줄. 서버 lib/ops.js toTicket 과 같은 모양.
class SupportTicket {
  SupportTicket.fromMap(Map<dynamic, dynamic> m)
    : id = '${m['id'] ?? ''}',
      isInquiry = m['kind'] == 'inquiry',
      targetName = '${m['target_name'] ?? ''}',
      reason = '${m['reason'] ?? ''}',
      detail = '${m['detail'] ?? ''}',
      at = _date(m['at']),
      open = m['status'] == 'open',
      resolution = '${m['resolution'] ?? ''}',
      reply = '${m['reply'] ?? ''}',
      resolvedAt = _date(m['resolved_at']);

  final String id;
  final bool isInquiry;
  final String targetName;
  final String reason;
  final String detail;
  final DateTime? at;
  final bool open;
  final String resolution;
  final String reply;
  final DateTime? resolvedAt;

  static DateTime? _date(Object? ms) => ms is num && ms > 0
      ? DateTime.fromMillisecondsSinceEpoch(ms.toInt())
      : null;
}

enum PushResult { on, denied, closed, error }

/// 푸시에 실린 주소(…/support.html#t-글id)에서 글 id. 고객센터 알림이 아니면 null.
String? supportIdFromPush(Map<String, dynamic> data) {
  final u = Uri.tryParse('${data['url'] ?? ''}');
  if (u == null || !u.path.endsWith('/support.html')) return null;
  return u.fragment.startsWith('t-') ? u.fragment.substring(2) : '';
}

typedef ServerCall =
    Future<Map<dynamic, dynamic>> Function(
      String name,
      Map<String, dynamic> data,
    );

class SupportService {
  /// DI 시임 — 테스트에서 서버와 기기 토큰을 대신한다.
  SupportService({ServerCall? call, Future<String?> Function()? askToken})
    : _call = call ?? _callServer,
      _askToken = askToken ?? _requestToken;

  final ServerCall _call;
  final Future<String?> Function() _askToken;

  static const _key = 'support_receipts';
  static const _checkKey = 'support_checked';
  static const _max = 30; // 서버(ops.js RECEIPT_MAX)와 같은 값
  static const _checkEvery = Duration(hours: 6);

  static Future<Map<dynamic, dynamic>> _callServer(
    String name,
    Map<String, dynamic> data,
  ) async {
    final res = await FirebaseFunctions.instance.httpsCallable(name).call(data);
    return res.data as Map<dynamic, dynamic>;
  }

  /// 권한을 묻고 기기 토큰을 받는다. 거절하면 null.
  static Future<String?> _requestToken() async {
    final m = FirebaseMessaging.instance;
    final s = await m.requestPermission();
    if (s.authorizationStatus != AuthorizationStatus.authorized) return null;
    final token = await m.getToken();
    if (token == null) throw StateError('no-token');
    return token;
  }

  Future<List<Map<String, dynamic>>> _read() async {
    final p = await SharedPreferences.getInstance();
    try {
      return [
        for (final r in jsonDecode(p.getString(_key) ?? '[]') as List)
          if (r is Map && r['id'] is String) Map<String, dynamic>.from(r),
      ];
    } catch (_) {
      return [];
    }
  }

  Future<void> _write(List<Map<String, dynamic>> list) async {
    final p = await SharedPreferences.getInstance();
    final from = list.length > _max ? list.length - _max : 0;
    await p.setString(_key, jsonEncode(list.sublist(from)));
  }

  /// [guestUid]: 로그인 없이 보냈을 때만 익명 uid.
  Future<void> addReceipt(String id, {String? guestUid}) async {
    await _write([
      ...await _read(),
      {'id': id, 'uid': ?guestUid},
    ]);
  }

  /// 내가 보낸 글. fresh 는 이번에 처음 처리된 것으로 본 글의 수.
  Future<({List<SupportTicket> items, int fresh})> fetchMine() async {
    final receipts = [
      for (final r in await _read())
        if (r['uid'] != null) {'id': r['id'], 'uid': r['uid']},
    ];
    final res = await _call('mySupport', {'receipts': receipts});
    final items = [
      for (final m in (res['items'] as List? ?? const []))
        SupportTicket.fromMap(m as Map),
    ];
    final closed = {
      for (final it in items)
        if (!it.open) it.id,
    };
    var fresh = 0;
    final list = await _read();
    for (final r in list) {
      if (closed.contains(r['id']) && r['done'] != true) {
        r['done'] = true;
        fresh++;
      }
    }
    await _write(list);
    return (items: items, fresh: fresh);
  }

  /// 지도를 열 때: 답을 기다리는 글이 있을 때만, 6시간에 한 번 조용히 확인한다.
  Future<bool> hasNewReply() async {
    if (!(await _read()).any((r) => r['done'] != true)) return false;
    final p = await SharedPreferences.getInstance();
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - (p.getInt(_checkKey) ?? 0) < _checkEvery.inMilliseconds) {
      return false;
    }
    await p.setInt(_checkKey, now);
    try {
      return (await fetchMine()).fresh > 0;
    } catch (e) {
      debugPrint('답글 확인 실패: $e');
      return false;
    }
  }

  /// 답글 푸시를 켠 글 id.
  Future<Set<String>> pushIds() async => {
    for (final r in await _read())
      if (r['push'] == true) r['id'] as String,
  };

  /// 이 글에 답이 오면 이 기기로 푸시를 받는다. 기기 정보는 서버가 답을 보내면서 지운다.
  Future<PushResult> enablePush(String id) async {
    try {
      final token = await _askToken();
      if (token == null) return PushResult.denied;
      final list = await _read();
      var receipt = list.where((r) => r['id'] == id).firstOrNull;
      final res = await _call('supportPush', {
        'op': 'add',
        'id': id,
        'uid': receipt?['uid'] ?? '',
        'lang': appLang.value,
        'device': {'fcm': token},
      });
      if (res['status'] != 'ok') return PushResult.closed;
      if (receipt == null) list.add(receipt = {'id': id});
      receipt['push'] = true;
      await _write(list);
      Track.event('support_push_on');
      return PushResult.on;
    } catch (e) {
      debugPrint('답글 푸시 켜기 실패: $e');
      return PushResult.error;
    }
  }
}

/// 켠 결과를 알려 줄 문구
String pushResultText(PushResult r) => switch (r) {
  PushResult.on => t('sp_push_on'),
  PushResult.denied => t('sp_push_denied'),
  PushResult.closed => t('sp_push_closed'),
  PushResult.error => t('sp_push_error'),
};
