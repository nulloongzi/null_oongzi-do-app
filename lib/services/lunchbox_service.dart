// lunchbox_service.dart — 도시락(찜한 팀 5칸 + 커스텀 팀). 웹 lunchbox.js 포팅.
// 로그인했으면 Firestore 비공개 서브컬렉션 users/{uid}/private/profile 에,
// 로그인 전이면 기기(SharedPreferences)에 담는다(웹 localStorage 폴백과 같음).
// 로그인하면 기기에 담아 둔 것을 계정으로 옮긴다(웹 auth.js 머지와 같은 규칙).
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'analytics.dart';
import 'i18n.dart';

/// 도시락이 저장됐다는 신호. 저장할 때마다 올린다 → FriendsHub 가 듣고
/// 밥친구에게 보이는 사본(friend_share_service.dart)을 맞춘다.
final lunchboxChanged = ValueNotifier<int>(0);

class LunchboxData {
  final List<String?> bookmarks; // 길이 5
  final Map<String, dynamic> customTeams; // id -> {name, schedule, ...}
  LunchboxData(this.bookmarks, this.customTeams);
}

class LunchboxService {
  // DI 시임: 테스트에서 fake 주입. 기본값은 프로덕션 싱글턴(동작 불변).
  LunchboxService({FirebaseFirestore? db})
    : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  DocumentReference<Map<String, dynamic>> _ref(String uid) =>
      _db.collection('users').doc(uid).collection('private').doc('profile');

  // 로그인 전 기기 저장 키(웹 nulloong_bookmarks / nulloong_custom_teams 와 같은 이름)
  static const guestBookmarksKey = 'nulloong_bookmarks';
  static const guestCustomTeamsKey = 'nulloong_custom_teams';

  /// 저장 문서(또는 기기 값)를 5칸 + 커스텀 팀으로 다듬는다. 모양이 이상해도 안전하게.
  static LunchboxData _parse(Object? bm, Object? ct) {
    final slots = List<String?>.filled(5, null);
    if (bm is List) {
      for (var i = 0; i < 5 && i < bm.length; i++) {
        final v = bm[i];
        slots[i] = v is String ? v : null;
      }
    }
    final custom = ct is Map
        ? Map<String, dynamic>.from(ct.map((k, v) => MapEntry(k.toString(), v)))
        : <String, dynamic>{};
    return LunchboxData(slots, custom);
  }

  static Object? _decode(String? raw) {
    if (raw == null) return null;
    try {
      return jsonDecode(raw);
    } catch (_) {
      return null;
    }
  }

  static Future<LunchboxData> _loadGuest() async {
    final p = await SharedPreferences.getInstance();
    return _parse(
      _decode(p.getString(guestBookmarksKey)),
      _decode(p.getString(guestCustomTeamsKey)),
    );
  }

  static Future<void> _saveGuest(LunchboxData data) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(guestBookmarksKey, jsonEncode(data.bookmarks));
    await p.setString(guestCustomTeamsKey, jsonEncode(data.customTeams));
  }

  /// uid 가 null 이면 로그인 전 — 기기에 담긴 도시락을 읽는다.
  Future<LunchboxData> load(String? uid) async {
    if (uid == null) return _loadGuest();
    final snap = await _ref(uid).get();
    final d = snap.data() ?? <String, dynamic>{};
    return _parse(d['bookmarks'], d['customTeams']);
  }

  Future<void> save(String? uid, LunchboxData data) async {
    if (uid == null) {
      await _saveGuest(data);
      lunchboxChanged.value++;
      return;
    }
    await _ref(uid).set({
      'bookmarks': data.bookmarks,
      'customTeams': data.customTeams,
    }, SetOptions(merge: true));
    lunchboxChanged.value++;
  }

  // 트랜잭션 기반 read-modify-write(동시 쓰기 클로버 방지).
  // apply: bookmarks(길이5)·customTeams를 제자리 변형. null 반환=성공(커밋), 그 외=메시지(쓰기 없음).
  Future<String?> _mutate(
    String? uid,
    String? Function(List<String?> bookmarks, Map<String, dynamic> custom)
    apply,
  ) async {
    if (uid == null) {
      // 로그인 전: 기기 값으로 같은 검사·변경을 한다(트랜잭션 불필요).
      try {
        final d = await _loadGuest();
        final err = apply(d.bookmarks, d.customTeams);
        if (err != null) return err;
        await _saveGuest(d);
        lunchboxChanged.value++;
        return null;
      } catch (_) {
        return t('lb_save_err');
      }
    }
    try {
      return await _db
          .runTransaction<String?>((txn) async {
            final ref = _ref(uid);
            final snap = await txn.get(ref);
            final d = snap.data() ?? <String, dynamic>{};
            final slots = List<String?>.filled(5, null);
            final bm = d['bookmarks'];
            if (bm is List) {
              for (var i = 0; i < 5 && i < bm.length; i++) {
                final v = bm[i];
                slots[i] = v is String ? v : null;
              }
            }
            final ct = d['customTeams'];
            final custom = ct is Map
                ? Map<String, dynamic>.from(
                    ct.map((k, v) => MapEntry(k.toString(), v)),
                  )
                : <String, dynamic>{};
            final err = apply(slots, custom);
            if (err != null) return err; // 검증 실패 → 쓰기 없이 메시지
            txn.set(ref, {
              'bookmarks': slots,
              'customTeams': custom,
            }, SetOptions(merge: true));
            return null;
          })
          .then((err) {
            if (err == null) lunchboxChanged.value++;
            return err;
          });
    } catch (_) {
      return t('lb_save_err');
    }
  }

  /// 찜하기. null=성공, 그 외=사용자 메시지.
  Future<String?> addBookmark(String? uid, String teamId) async {
    final err = await _mutate(uid, (bm, custom) {
      if (bm.contains(teamId)) return t('lb_already');
      final idx = bm.indexWhere((e) => e == null);
      if (idx == -1) return t('lb_full');
      bm[idx] = teamId;
      return null;
    });
    if (err == null) Track.event('add_bookmark');
    return err;
  }

  /// 찜 해제(도시락에서 빼기). null=성공.
  Future<String?> removeBookmark(String? uid, String teamId) async {
    var removed = false;
    final err = await _mutate(uid, (bm, custom) {
      final idx = bm.indexWhere((e) => e == teamId);
      if (idx == -1) {
        removed = false; // 재시도 시 직전 시도 값 잔존 방지
        return null; // 이미 없음
      }
      bm[idx] = null;
      removed = true;
      return null;
    });
    if (err == null && removed) Track.event('remove_bookmark');
    return err;
  }

  /// 커스텀 팀 추가 + 찜. null=성공, 그 외=메시지.
  Future<String?> addCustomTeam(
    String? uid,
    String name,
    String schedule,
  ) async {
    return _mutate(uid, (bm, custom) {
      final idx = bm.indexWhere((e) => e == null);
      if (idx == -1) return t('lb_full');
      final id = 'custom_${DateTime.now().millisecondsSinceEpoch}';
      custom[id] = {'id': id, 'name': name, 'schedule': schedule};
      bm[idx] = id;
      return null;
    });
  }

  /// 로그인 전 기기에 담아 둔 도시락을 계정으로 옮긴다(웹 auth.js 머지와 같은 규칙).
  /// 커스텀 팀은 합치고(계정 쪽이 같은 id면 계정 것), 찜은 계정에 없는 것만 빈 칸에 채운다.
  /// 칸이 모자라 못 옮긴 찜은 버린다(웹과 같음). 옮기고 나면 기기 값을 지운다.
  /// 옮길 게 없거나 저장에 실패하면 false(실패 시 기기 값은 남겨 다음 로그인 때 다시 시도).
  Future<bool> mergeGuestInto(String uid) async {
    final local = await _loadGuest();
    final hasLocal =
        local.bookmarks.any((b) => b != null) || local.customTeams.isNotEmpty;
    if (!hasLocal) return false;
    final err = await _mutate(uid, (bm, custom) {
      final merged = {...local.customTeams, ...custom};
      custom
        ..clear()
        ..addAll(merged);
      for (final id in local.bookmarks) {
        if (id == null || bm.contains(id)) continue;
        final idx = bm.indexWhere((e) => e == null);
        if (idx != -1) bm[idx] = id;
      }
      return null;
    });
    if (err != null) return false;
    final p = await SharedPreferences.getInstance();
    await p.remove(guestBookmarksKey);
    await p.remove(guestCustomTeamsKey);
    return true;
  }

  static StreamSubscription<User?>? _mergeSub;

  /// 도시락 주인: 실명 로그인한 계정 uid, 로그인 전이면 null(기기에 담는다).
  /// 익명 계정(픽업 무로그인 등록용)도 로그인 전으로 본다 — 익명 계정은 실명 로그인 때
  /// 버려지므로, 거기 담으면 나중에 도시락이 사라진다(밥친구 FriendsHub 와 같은 기준).
  static String? ownerUid() {
    final u = FirebaseAuth.instance.currentUser;
    return (u == null || u.isAnonymous) ? null : u.uid;
  }

  /// 실명 로그인하는 순간 기기 도시락을 계정으로 옮긴다. 여러 번 불러도 한 번만 구독한다.
  static void startGuestMerge() {
    _mergeSub ??= FirebaseAuth.instance.authStateChanges().listen((u) {
      if (u != null && !u.isAnonymous) {
        unawaited(LunchboxService().mergeGuestInto(u.uid));
      }
    });
  }
}
