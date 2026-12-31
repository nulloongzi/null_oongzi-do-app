// map_screen.dart — 네이티브 네이버지도(flutter_naver_map) + Firestore 마커
// kakao_map_plugin(웹뷰) → flutter_naver_map(네이티브)로 전환: 패닝 부드러움 + 한국 데이터.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show HapticFeedback, SystemNavigator;
import 'package:flutter_naver_map/flutter_naver_map.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/analytics.dart';
import '../services/sanitize.dart';
import '../services/data_repository.dart';
import '../services/club_admin.dart';
import '../services/club_filter.dart';
import '../services/contact_source.dart';
import '../services/deep_link_service.dart';
import '../services/profile_service.dart';
import '../services/friends_service.dart';
import '../services/i18n.dart';
import '../services/pickup_filter.dart';
import '../services/region_match.dart';
import '../services/schedule_parse.dart';
import '../services/share_service.dart';
import '../services/story_share.dart';
import '../services/support_service.dart';
import '../services/this_week.dart';
import '../services/urgent.dart';
import '../services/urgent_service.dart';
import '../services/lunchbox_service.dart';
import '../services/map_scene.dart';
import '../services/my_places.dart';
import '../services/near_alert.dart';
import '../theme.dart';
import 'detail_sheet.dart';
import 'near_alert_sheet.dart';
import 'support_sheet.dart';
import '../widgets/guide_panel.dart';
import '../widgets/map_top_bar.dart';
import '../widgets/near_alert_row.dart';
import '../widgets/near_list_sheet.dart';
import 'login_screen.dart';
import 'pickup_form_screen.dart';
import 'places_map_screen.dart';
import 'anchigi_screen.dart';
import 'club_form_screen.dart';
import 'lunchbox_screen.dart';
import 'profile_screen.dart';
import 'share_image_screen.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/warm_avatar.dart';
import '../widgets/center_popup.dart' show lunchboxFabKey, profileFabKey;
import '../widgets/filter_fields.dart';
import '../widgets/glass_surface.dart';
import '../widgets/reel_card.dart';
import '../widgets/map_detail_panel.dart';
import '../widgets/map_marker_layers.dart';
import '../widgets/map_picker.dart' show mapPickerDemoConfirm;
import '../widgets/pickup_list_sheet.dart';
import '../widgets/recruit_sheet.dart';
import '../widgets/room_sheet.dart';
import '../widgets/share_menu.dart';
import '../widgets/sticker_card.dart';
import '../widgets/story_card.dart';
import '../widgets/urgent_sheet.dart';
import '../widgets/empty_mark.dart';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

/// 마케팅 자산 자동 캡처 빌드 플래그(`--dart-define=CAPTURE_MODE=true`).
/// 켜져 있을 때만 `?capture=` 딥링크가 화면을 결정적으로 이동한다(일반 릴리즈엔 무영향).
// kCaptureMode 는 services/deep_link_service.dart 에 있다(등록 폼·피커와 공유).

/// GPU 없는 CI 에뮬(SwiftShader)용 완화 플래그.
/// 고배율 타일이 오지 않고 카메라 이동 중 렌더가 깨져, 축척을 낮추고 fitBounds 를
/// 건너뛴다. **로컬/실기기(진짜 GPU)에서는 켜지 않는다** — 앱의 실제 동작 그대로가
/// 더 좋은 그림이고, 그게 홍보 영상에 맞다.
const bool kCaptureLowGpu = bool.fromEnvironment('CAPTURE_LOW_GPU');

class _MapScreenState extends State<MapScreen> {
  NaverMapController? _controller;
  final _repo = DataRepository();
  List<Club> _clubs = [];
  List<PickupSpot> _spots = [];
  String _tab = 'clubs'; // 'clubs' | 'pickup'
  // 픽업 목록 시트의 상세 모드 대상. null=목록. (상세는 별도 패널이 아니라 시트의 모드)
  PickupSpot? _selectedSpot;
  bool _loading = true;
  String? _error;
  ClubFilter _filter = const ClubFilter(); // 동호회 필터/검색
  bool _pkEnglishOnly = false; // 픽업: English OK만
  String _pkRegion = ''; // 픽업: 지역 칩. '' = 전체
  String _pkLevel = ''; // 픽업: 레벨. '' = 전체
  // 픽업 목록은 지도와 공존하는 드래그 시트(PickupListSheet)로 상시 표시한다.
  // 시트 높이/드래그 상태는 그 위젯이 자체 관리 → 드래그 시 MapScreen을 리빌드하지 않는다.
  bool _isAdmin = false; // 관리자(픽업 모더레이션 삭제)
  final _search = TextEditingController(); // 상단 검색바 (동호회=필터키워드 / 픽업=목록검색)
  final _deepLinks = DeepLinkService();
  final List<StreamSubscription<Object?>> _replySubs = [];
  int _replyTurn = 0;
  NOverlayImage? _clusterIcon; // 클러스터 노란 원 (런타임 생성)
  _ReelPeek? _reelPeek; // 마커 롱프레스 → 블러+릴스 미리보기(인스타 피드 꾹 누르기 느낌)
  DateTime? _lastBackPress; // 뒤로가기 2번 종료 판정

  @override
  void initState() {
    super.initState();
    _load();
    _deepLinks.start(_handleDeepLink);
    if (!kCaptureMode) _watchReplies();
    FriendsHub.instance.start(); // 밥친구: 로그인(익명 제외)하면 관계 구독 → 🍚 배지
    LunchboxService.startGuestMerge(); // 로그인 전 담은 도시락 → 로그인하면 계정으로
    focusMapRequest.addListener(_onFocusMapRequest);
    openHitRequest.addListener(_onOpenHit);
    clubsReloadRequest.addListener(_onClubsReloadRequest);
    _roomTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _refreshRoom(),
    );
    // 첫 로그인 시 밥이름 프로필 생성 (조용히, 실패 무시)
    final uid = _repo.currentUid;
    if (uid != null) {
      ProfileService().ensureProfile(uid).then((_) {}, onError: (_) {});
    }
  }

  @override
  void dispose() {
    focusMapRequest.removeListener(_onFocusMapRequest);
    openHitRequest.removeListener(_onOpenHit);
    clubsReloadRequest.removeListener(_onClubsReloadRequest);
    detailPanel.value = null; // 화면 떠날 때 잔존 패널 정리
    _layers.dispose();
    _searchDebounce?.cancel();
    _roomTimer?.cancel();
    _search.dispose();
    _deepLinks.dispose();
    for (final s in _replySubs) {
      s.cancel();
    }
    super.dispose();
  }

  // 상단 검색: 동호회=필터 키워드 + 결과맞춤 / 픽업=목록·마커 재필터.
  // 글자마다 다시 그리지 않고 300ms 쉬면 한 번. 그리기가 끝난 뒤에 카메라를 옮긴다 —
  // 먼저 옮기면 줌 이름표 판단이 곧 지워질 옛 핀에 적용됐다.
  void _onSearch(String v) {
    if (_tab == 'clubs') {
      setState(() => _filter = _filter.copyWith(keyword: v));
    } else {
      setState(() {});
    }
    _applySoon(const Duration(milliseconds: 300));
  }

  void _applySoon(Duration wait) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(wait, () async {
      if (!mounted) return;
      await _refreshMarkers();
      if (mounted && _tab == 'clubs') _fitToFilter();
    });
  }

  // 픽업: 지역 + English-OK + 검색어(제목/장소/주소/인스타) 필터.
  // 순수 로직은 pickup_filter.dart — 웹 js/pickup-filter.js 와 같은 규칙이라 공유 링크가 재현된다.
  List<PickupSpot> _visibleSpots() => filterPickupSpots(
    _spots,
    region: _pkRegion,
    level: _pkLevel,
    englishOnly: _pkEnglishOnly,
    keyword: _search.text,
  );

  /// 픽업 목록 시트 FAB의 하단 여백 — peek 시트 윗변 바로 위에 등록/내위치 FAB.
  /// (시트를 peek 위로 확장하면 불투명 시트가 FAB을 덮으므로 위치는 고정.)
  double _pkFabBottom(BuildContext context) =>
      MediaQuery.of(context).size.height * kSheetPeekRatio + 14;

  // 📍 내 위치로 이동(추적 follow). 권한 거부 시 무시.
  Future<void> _moveToMe() async {
    try {
      final st = await Permission.location.request();
      if (st.isGranted) {
        _controller?.setLocationTrackingMode(NLocationTrackingMode.follow);
      }
    } catch (_) {}
  }

  // 신고·문의 답글: 푸시를 누르면 고객센터의 그 글로 간다. 푸시를 켜지 않은 사람도 앱을 열거나
  // 로그인할 때마다 못 본 답이 있는지 확인해 알린다(웹 js/support-receipts.js 와 같음).
  Future<void> _watchReplies() async {
    void open(RemoteMessage m) {
      final id = supportIdFromPush(m.data);
      if (id != null && mounted) showSupportSheet(context, focusId: id);
    }

    _replySubs
      ..add(FirebaseMessaging.onMessageOpenedApp.listen(open))
      ..add(
        FirebaseMessaging.onMessage.listen((m) {
          if (supportIdFromPush(m.data) != null) _checkReplies();
        }),
      );
    var opened = false;
    try {
      final first = await FirebaseMessaging.instance.getInitialMessage();
      if (first != null) {
        opened = true;
        open(first);
      }
    } catch (e) {
      debugPrint('푸시로 연 글 확인 실패: $e');
    }
    if (!mounted) return;
    _replySubs.add(
      FirebaseAuth.instance.authStateChanges().listen((_) {
        // 푸시로 고객센터를 연 참이면 첫 확인은 건너뛴다
        if (opened) {
          opened = false;
          return;
        }
        _checkReplies();
      }),
    );
  }

  Future<void> _checkReplies() async {
    final turn = ++_replyTurn;
    final uid = _repo.currentUid;
    final service = SupportService();
    final fresh = await service.unseenReplies(
      member: uid != null && !_repo.isAnonymous,
    );
    // 확인하는 사이 계정이 바뀌었으면 앞 계정의 답은 버린다
    if (fresh.isEmpty || !mounted || turn != _replyTurn) return;
    await showReplyNotice(context, fresh, service: service);
  }

  // 게스트 모드(A1): 로그인 필요한 액션 앞 공통 가드 — 로그인 화면 push 후 상태 갱신.
  Future<bool> _ensureLogin() async {
    // 주소 찾기·픽업 때문에 익명으로 들어와 있는 것은 로그인이 아니다
    bool out() => _repo.currentUid == null || _repo.isAnonymous;
    if (!out()) return true;
    _snack(t('login_required'));
    await openLogin(context);
    if (!mounted || out()) return false;
    // 세션 중 로그인 → 관리자 상태 갱신
    _repo
        .isAdmin()
        .then((v) {
          if (mounted && v != _isAdmin) setState(() => _isAdmin = v);
        })
        .catchError((_) {});
    return true;
  }

  // 도시락/프로필: 풀스크린 라우트 대신 지도 위 모달 시트(웹 오버레이 동작 대응).
  Future<void> _openLunchbox() async {
    // 도시락은 로그인 없이도 연다(웹과 같음). 로그인 전엔 기기에 담고, 로그인하면 옮긴다.
    showLunchboxSheet(context);
  }

  Future<void> _openProfile() async {
    if (!await _ensureLogin() || !mounted) return;
    showProfileSheet(context);
  }

  // 딥링크(?club=/?spot=) → 탭 전환 + 상세 오픈. 메모리에 없으면 단건 조회.
  Future<void> _handleDeepLink(DeepLink d) async {
    if (!mounted) return;
    if (d.kind == 'capture') {
      if (kCaptureMode) _runCapture(d.id, d.lang);
      return;
    }
    // 켜는 시트나 목록, 내 장소를 띄운 채 홈에 나갔다가 알림을 누르면, 그 화면이 팀 상세를 가린다
    if (_nearSheetOpen || _placesOpen) {
      Navigator.of(context).popUntil((r) => r.isFirst);
    }
    // 밥친구 초대 링크 → 로그인 뒤 🍚 팝업 둘째 장의 추가 화면에서 코드를 바로 찾는다
    if (d.kind == 'invite') {
      Track.event('deep_link_open', {'invite': 1});
      if (!await _ensureLogin() || !mounted) return;
      showProfileSheet(context, initialPage: 1, inviteCode: d.id);
      return;
    }
    if (d.kind == 'near') {
      Track.event('deep_link_open', {'near': 1});
      await _openNearList(parseNearKeys(d.id));
      return;
    }
    Track.event(
      'deep_link_open',
      d.kind == 'club' ? {'club_id': d.id} : {'spot_id': d.id},
    );
    if (d.kind == 'club') {
      final c = await _findClub(d.id);
      if (c != null && mounted) {
        setState(() => _tab = 'clubs');
        _refreshMarkers();
        showClubDetail(
          context,
          c,
          currentUid: _repo.currentUid,
          isAdmin: _isAdmin,
          onChanged: _load,
        );
      }
    } else {
      final s = await _findSpot(d.id);
      if (s != null && mounted) {
        setState(() => _tab = 'pickup');
        _refreshMarkers();
        _selectSpot(s);
      }
    }
  }

  Future<Club?> _findClub(String id) async =>
      _clubs.where((c) => c.id == id).firstOrNull ?? await _repo.getClub(id);

  Future<PickupSpot?> _findSpot(String id) async =>
      _spots.where((s) => s.id == id).firstOrNull ?? await _repo.getSpot(id);

  // 새 동네 알림(여러 곳): 알린 곳의 목록을 그 동네 지도 위에 띄우고, 고르면 상세로 간다.
  Future<void> _openNearList(List<({bool pickup, String id})> keys) async {
    final found = await Future.wait([
      for (final k in keys)
        (k.pickup ? _findSpot(k.id) : _findClub(k.id)).then<Object?>(
          (p) => p,
          onError: (Object e) {
            debugPrint('새 동네 알림의 팀을 못 읽음: $e');
            return null;
          },
        ),
    ]);
    final places = found.nonNulls.toList();
    if (!mounted) return;
    if (places.isEmpty) {
      _snack(t('na_list_error'));
      return;
    }
    // 뒤의 지도. 동호회와 픽업은 핀이 다른 탭에 있어, 동호회가 있으면 그쪽을 보여 준다
    final club = places.whereType<Club>().firstOrNull;
    final spot = places.whereType<PickupSpot>().firstOrNull;
    final lat = club?.lat ?? spot?.lat, lng = club?.lng ?? spot?.lng;
    _nearTarget = lat == null || lng == null ? null : (lat: lat, lng: lng);
    _setTopPanel(null);
    _onTab(club != null ? 'clubs' : 'pickup');
    unawaited(_refreshMarkers().then((_) => _showNearTarget()));

    _nearSheetOpen = true;
    final picked = await showNearListSheet(context, places);
    _nearSheetOpen = false;
    if (!mounted) return;
    if (picked is Club) {
      _onTab('clubs');
      await _focusAndShowClub(picked);
    } else if (picked is PickupSpot) {
      _onTab('pickup');
      await _focusAndShowSpot(picked);
    }
  }

  // 새 동네 알림으로 열었을 때 보여 줄 곳. 지도가 아직 없으면 onMapReady 에서 옮긴다.
  ({double lat, double lng})? _nearTarget;
  static const _nearZoom = 11.5; // 알림 반경(5km)이 화면에 들어오는 축척

  // 움직이며 확대하지 않고 바로 옮긴다: 확대하는 도중에 핀을 올리면 네이버 지도의 묶음 기능이
  // 앱을 끌 때가 있다(clustering AssertionError, 12-24 에뮬레이터).
  Future<void> _showNearTarget() async {
    final at = _nearTarget;
    if (at == null || _controller == null) return;
    _nearTarget = null;
    await _controller!.updateCamera(
      NCameraUpdate.scrollAndZoomTo(
        target: NLatLng(at.lat, at.lng),
        zoom: _nearZoom,
      )..setAnimation(
        animation: NCameraAnimation.none,
        duration: Duration.zero,
      ),
    );
  }

  bool _nearSheetOpen = false; // 켜는 시트나 알린 곳의 목록
  bool _placesOpen = false; // 내 장소 지도

  Future<void> _openNearAlert() async {
    _setTopPanel(null);
    _nearSheetOpen = true;
    await showNearAlertSheet(context, clubs: _clubs, spots: _spots);
    _nearSheetOpen = false;
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([
        _repo.loadClubs(),
        _repo.loadPickups(),
      ]);
      if (!mounted) return;
      setState(() {
        _clubs = results[0] as List<Club>;
        _spots = results[1] as List<PickupSpot>;
        // 상세 모드 중 재로드(수정·삭제 후)면 같은 id의 최신 문서로 교체, 사라졌으면 목록으로
        final sel = _selectedSpot;
        if (sel != null) {
          PickupSpot? fresh;
          for (final x in _spots) {
            if (x.id == sel.id) {
              fresh = x;
              break;
            }
          }
          _selectedSpot = fresh;
        }
        _loading = false;
      });
      _refreshMarkers();
      unawaited(NearAlertService().sync(_clubs, _spots));
      // 관리자 여부(픽업 모더레이션 삭제 권한) — 비동기, 실패 무시.
      _repo.isAdmin().then((v) {
        if (mounted && v != _isAdmin) setState(() => _isAdmin = v);
      });
    } catch (e) {
      debugPrint('data load: $e');
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  // 웹과 동일한 마커 이미지(assets/markers). 원본 224x294 → 32x42로 표시.
  static final _clubIcon = NOverlayImage.fromAssetImage(
    'assets/markers/marker_yellow.png',
  );
  static final _pickupIcon = NOverlayImage.fromAssetImage(
    'assets/markers/marker_red.png',
  );
  static const _markerSize = Size(38, 48); // 기본 핀(라벨 없음) — 약간 키움
  static const _labelSize = Size(170, 76); // 이름 알약 포함 마커
  // 라벨 on/off 데드밴드(히스테리시스): 경계 근처 미세 줌이 표시를 깜빡이며 토글하지 않도록.
  static const _labelZoomShow = 12.2; // 이 줌 이상 → 이름 알약 켜기
  static const _labelZoomHide = 11.8; // 이 줌 미만 → 끄기 (사이 구간은 현 상태 유지)
  // 급구 라벨은 3단계 더 멀리서도 보인다 — 웹 map-core.js(카카오 레벨 ≤8 급구 / ≤5 일반)와
  // 같은 차이. 카카오 레벨 1 = 네이버 줌 1(둘 다 한 단계에 축척 2배)이라 줌으로 3을 뺀다.
  static const _urgentLabelZoomDelta = 3.0;
  static const _focusZoom = 15.0; // 마커 탭 시 확대 축척
  static const _captureFocusZoom = 12.5; // 저사양 캡처용(타일이 실제로 렌더되는 축척)
  // fitBounds 를 쓸 최소 경계 크기(위경도 도). 이보다 좁으면 최대 축척까지 확대돼
  // 타일 없는 빈 화면이 되므로 고정 축척으로 중심 이동한다. 0.01도 ≈ 1.1km.
  static const _minFitSpanDeg = 0.01;
  // 이전 카메라의 축척을 물려받을 상한. 이게 없으면 한 번 과확대된 상태가
  // 이후 모든 이동에 계속 전파된다(줌아웃 방지 규칙 때문).
  static const _maxInheritZoom = 16.0;
  bool _showLabels = false; // 현재 줌이 임계 이상? (스테이지3=알약 표시)
  bool _showUrgentLabels = false; // 급구 라벨 임계(일반보다 3단계 멀리) 이상?

  // 지도 마커 두 층(발견=묶음 · 신호=급구). 마커를 올리고 지우는 건 여기만 한다.
  late final _layers = MapMarkerLayers(
    labeledIcon: (m) => _labeledIcon(
      m.name,
      red: m.red,
      urgent: m.urgent,
      marks: m.marks,
      verified: m.verified,
    ),
    baseIcon: (m) => m.red ? _pickupIcon : _clubIcon,
    onTap: _onMarkerTap,
    labelSize: _labelSize,
    markerSize: _markerSize,
  );
  Timer? _searchDebounce; // 검색창: 마지막 글자 뒤 잠깐 기다렸다 한 번만 다시 그린다
  // '여기 자리 있어요?' 는 시각에 따라 바뀐다(마감이 지난 급구·끝난 운동이 빠진다).
  // 화면이 다시 그려질 때만 계산하면 앱을 켜 둔 채로는 낡은 항목이 남으므로 1분마다 다시 본다.
  Timer? _roomTimer;

  // 마커 라벨 아이콘 캐시(이름·상태별 1회 렌더) + 핀 에셋 프리캐시(미로드 시 핀이 빈칸으로 캡처되는 것 방지)
  final Map<String, NOverlayImage> _labelIconCache = {};
  Future<void>? _prewarm;
  Future<void> _ensurePrewarm() {
    return _prewarm ??= () async {
      try {
        await precacheImage(
          const AssetImage('assets/markers/marker_yellow.png'),
          context,
        );
        if (!mounted) return; // await 사이 화면 이탈 시 context 사용 금지
        await precacheImage(
          const AssetImage('assets/markers/marker_red.png'),
          context,
        );
      } catch (_) {}
    }();
  }

  // 핀 위에 이름 알약(흰 배경 + 인증 배지) — 웹 마커 라벨. fromWidget 1회 렌더 후 캐시.
  Future<NOverlayImage?> _labeledIcon(
    String name, {
    required bool red,
    required bool urgent,
    String marks = '',
    required bool verified,
  }) async {
    final key =
        '${red ? "r" : "y"}|${urgent ? "u" : "n"}|${verified ? "v" : ""}|$marks|$name';
    final hit = _labelIconCache[key];
    if (hit != null) return hit;
    await _ensurePrewarm();
    if (!mounted) return null;
    try {
      final img = await NOverlayImage.fromWidget(
        size: _labelSize,
        context: context,
        widget: Directionality(
          textDirection: TextDirection.ltr,
          child: SizedBox(
            width: _labelSize.width,
            height: _labelSize.height,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(
                      color: urgent
                          ? NurungjiColors.urgent
                          : const Color(0x22000000),
                      width: urgent ? 1.5 : 1,
                    ),
                    boxShadow: [
                      const BoxShadow(
                        color: Color(0x335D4037),
                        blurRadius: 3,
                        offset: Offset(0, 1),
                      ),
                      // 급구: 주황 글로우로 시선 끌기(웹 .label.urgent 맥박과 같은 색)
                      if (urgent)
                        BoxShadow(
                          color: NurungjiColors.urgent.withValues(alpha: 0.55),
                          blurRadius: 8,
                          spreadRadius: 1,
                        ),
                    ],
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          marks.isEmpty ? name : '$marks $name',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            // 급구 글자는 urgentInk(흰 바탕 5.6:1) — 웹과 같은 색
                            color: urgent
                                ? NurungjiColors.urgentInk
                                : NurungjiColors.dark,
                          ),
                        ),
                      ),
                      if (verified)
                        const Padding(
                          padding: EdgeInsets.only(left: 3),
                          child: Icon(
                            Icons.verified,
                            color: Color(0xFF1DA1F2),
                            size: 14,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 2),
                Image.asset(
                  red
                      ? 'assets/markers/marker_red.png'
                      : 'assets/markers/marker_yellow.png',
                  width: 34,
                  height: 44,
                ),
              ],
            ),
          ),
        ),
      );
      _labelIconCache[key] = img;
      return img;
    } catch (_) {
      return null;
    }
  }

  // 클러스터용 노란 원 아이콘 1회 생성
  Future<void> _ensureClusterIcon() async {
    if (_clusterIcon != null || !mounted) return;
    try {
      _clusterIcon = await NOverlayImage.fromWidget(
        widget: Container(
          width: 46,
          height: 46,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: NurungjiColors.yellow,
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x555D4037),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
        ),
        size: const Size(46, 46),
        context: context,
      );
    } catch (_) {}
  }

  // 위치 권한 + 내 위치 오버레이 (locationButtonEnable 버튼이 동작하도록)
  Future<void> _enableMyLocation() async {
    try {
      final status = await Permission.location.request();
      if (status.isGranted) {
        _controller?.setLocationTrackingMode(NLocationTrackingMode.noFollow);
      }
    } catch (_) {}
  }

  // 핀을 '시트 위 보이는 영역'의 중앙(화면 상단 ~30%)에 오도록 카메라 이동.
  // pivot으로 타깃 latlng를 화면 비율 위치에 배치(시트 peek가 하단 ~42% 가림 보정).
  // 시트를 먼저 출발시키고 카메라는 kSheetCameraLag 뒤에. 캡처 빌드는 촬영 시각(CAPTURE_BEAT)이
  // 맞춰져 있어 예전처럼 바로 움직인다.
  void _centerOnPinAfterSheet(double? lat, double? lng) {
    if (kCaptureMode) {
      unawaited(_centerOnPin(lat, lng));
      return;
    }
    unawaited(
      Future<void>.delayed(kSheetCameraLag, () {
        if (mounted) return _centerOnPin(lat, lng);
      }),
    );
  }

  Future<void> _centerOnPin(double? lat, double? lng) async {
    final c = _controller;
    if (c == null || lat == null || lng == null) return;
    // 상단(검색·티커·탭)과 하단 시트가 가리는 부분을 빼고 '보이는 지도'의 중앙에 핀 배치.
    final mq = MediaQuery.of(context);
    final h = mq.size.height;
    final mapTop = mq.padding.top;
    final mapH = h - mapTop - mq.padding.bottom;
    const topChrome = 172.0; // 검색바+티커+탭(대략, SafeArea 기준 px)
    final sheetTopInMap = h * 0.58 - mapTop; // 시트 peek 윗변
    final pivotY = (((topChrome + sheetTopInMap) / 2) / mapH)
        .clamp(0.18, 0.5)
        .toDouble();
    // 정해진 축척으로 확대(현재가 더 크면 유지 — 줌아웃 방지)
    // 캡처 빌드는 줌을 낮춘다: GPU 없는 CI 에뮬(SwiftShader)에서 고배율 타일이
    // 20초를 기다려도 안 와 지도가 연녹색 민무늬로 찍혔다(#32 04·05).
    double z = kCaptureLowGpu ? _captureFocusZoom : _focusZoom;
    try {
      final cam = await c.getCameraPosition();
      // 현재가 더 크면 유지하되, 비정상적으로 과확대된(타일 없는) 축척까지
      // 물려받지는 않는다 — 그러면 빈 지도가 다음 화면으로 계속 번진다.
      if (cam.zoom > z && cam.zoom <= _maxInheritZoom) z = cam.zoom;
    } catch (_) {}
    try {
      final update = NCameraUpdate.scrollAndZoomTo(
        target: NLatLng(lat, lng),
        zoom: z,
      )..setPivot(NPoint(0.5, pivotY));
      await c.updateCamera(update);
    } catch (_) {
      try {
        await c.updateCamera(
          NCameraUpdate.scrollAndZoomTo(target: NLatLng(lat, lng), zoom: z),
        );
      } catch (_) {}
    }
  }

  // 다른 화면(도시락통 등)이 "여기로 옮겨줘" 하고 남긴 요청 처리.
  void _onFocusMapRequest() {
    final r = focusMapRequest.value;
    if (r == null || !mounted) return;
    focusMapRequest.value = null; // 한 번 쓰고 비운다(같은 좌표 재요청도 먹히게)
    _centerOnPin(r.lat, r.lng);
  }

  // 다른 화면(도시락통 등)에서 연 상세가 팀을 고쳤다 — 마커·자리 목록이 낡지 않게 다시 읽는다.
  void _onClubsReloadRequest() {
    if (mounted) _load();
  }

  // 마커/티커 탭 → 핀을 보이는 영역 중앙으로 이동 + 상세 시트 오픈.
  // 카메라 이동과 시트 올라오기를 **함께** 시작한다(웹과 같음) — 카메라(800ms)를 기다렸다
  // 시트를 띄우면 탭한 뒤 한참 아무 일도 없어 보였다. docs/motion-spec.md M01·M16
  // 다만 카메라는 시트가 출발한 뒤 살짝(kSheetCameraLag) 늦게 — 네이티브 지도 애니메이션과
  // 시트 첫 프레임이 같은 순간에 몰려 시트가 출발하며 끊기던 것(2.13.0)을 피한다.
  Future<void> _focusAndShowClub(Club club) async {
    _centerOnPinAfterSheet(club.lat, club.lng);
    if (!mounted) return;
    showClubDetail(
      context,
      club,
      currentUid: _repo.currentUid,
      isAdmin: _isAdmin,
      onChanged: _load,
    );
  }

  /// 캡처 디렉터(kCaptureMode 전용). CI가 `?capture=<cmd>&lang=ko` 딥링크로 각 화면을
  /// **결정적으로** 연다 — 좌표/마커 위치에 비의존. 화면당 1회 콜드 실행을 가정.
  Future<void> _runCapture(String cmd, String? lang) async {
    if (lang == 'ko' || lang == 'en') appLang.value = lang!;
    // 데이터 로드 대기(최대 ~21s) + 타일/마커 안정 여유
    for (var i = 0; i < 70 && _clubs.isEmpty && mounted; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 800));
    if (!mounted) return;

    // 스틸 캡처(st_*)는 **리셋하지 않고** 델타만 적용한다.
    // 모션그래픽은 '오버레이 없는 배경'과 '오버레이 있는 화면' 두 장의 차이로
    // 시트 레이어와 좌표를 얻는데, 매 스텝 콜드 리셋을 하면 지도 카메라가 달라져
    // 두 장의 배경이 어긋나고 합성이 즉시 티가 난다. 따라서 st_* 는 같은 세션에서
    // 순차 딥링크(-S 없이)로 호출되며 카메라를 건드리지 않는다.
    if (cmd.startsWith('st_')) {
      await _runStill(cmd);
      return;
    }

    // 잔존 시트/다이얼로그(이전 캡처의 상세·공유 등) 정리 → 매 캡처를 깨끗한 지도에서 시작.
    Navigator.of(context).popUntil((r) => r.isFirst);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;

    // 예쁜 상세용 클럽 선택: 급구(빨간 배지) → 검증됨 → 첫 클럽.
    Club? pick() {
      if (_clubs.isEmpty) return null;
      for (final c in _clubs) {
        if (c.urgentActive) return c;
      }
      for (final c in _clubs) {
        if (c.isVerified) return c;
      }
      return _clubs.first;
    }

    switch (cmd) {
      case 'map':
        break; // 지도만(언어만 적용)
      case 'filter':
        _demoFilter(_filter);
        break;
      case 'pickup':
        setState(() {
          _tab = 'pickup';
          _selectedSpot = null;
        });
        _refreshMarkers();
        break;
      case 'login':
        await openLogin(context);
        break;
      case 'detail':
        final c = pick();
        if (c != null) await _focusAndShowClub(c);
        break;
      case 'share':
        final c = pick();
        if (c != null) {
          await _focusAndShowClub(c);
          await Future<void>.delayed(const Duration(milliseconds: 900));
          if (mounted) {
            showShareMenu(
              context,
              url: ShareService.clubUrl(c.id),
              shareTitle: c.name,
              onStory: () => shareStoryCard(context, StoryCardData.fromClub(c)),
              onFeed: () => shareFeedCard(context, StoryCardData.fromClub(c)),
              onSticker: () => saveReelFrame(
                context,
                StickerData.fromClub(c),
                track: {'club_id': c.id, 'via': 'menu'},
              ),
            );
          }
        }
        break;
      case 'story':
        // shareStoryCard()는 '링크 스티커' 1회 안내 다이얼로그부터 띄운다 — 스토어용으로는
        // 안내문이 아니라 카드 자체가 보여야 하므로 공유 이미지 미리보기 화면을 연다.
        // 도시락이 비면 카드가 휑하므로 일정 있는 팀 3개까지 시드(캡처 빌드 전용).
        try {
          final uid = await _repo.ensureUid();
          final lb = LunchboxService();
          var seeded = 0;
          for (final c in _clubs) {
            if (seeded >= 3) break;
            final hasSched =
                (c.schedule ?? '').isNotEmpty ||
                (c.scheduleRaw?.isNotEmpty ?? false);
            if (!hasSched) continue;
            await lb.addBookmark(uid, c.id);
            seeded++;
          }
        } catch (_) {}
        if (!mounted) return;
        await Navigator.push(
          context,
          MaterialPageRoute<void>(builder: (_) => const ShareImageScreen()),
        );
        break;
      case 'lunchbox':
        // 데모 찜 1건 시드 → 빈 화면 방지. 도시락은 로그인 없이 열리므로 익명 로그인이
        // 필요 없다 — 화면이 읽는 주인(ownerUid: 로그인 전이면 기기)과 같은 곳에 담는다.
        try {
          final c = pick();
          if (c != null) {
            await LunchboxService().addBookmark(
              LunchboxService.ownerUid(),
              c.id,
            );
          }
        } catch (_) {}
        if (mounted) showLunchboxSheet(context);
        break;
      case 'profile':
        try {
          await _repo.ensureUid();
        } catch (_) {}
        if (mounted) showProfileSheet(context);
        break;

      // ── 흐름(flow): 여러 기능을 한 테이크로 이어서 시연 ──────────────
      // 낱개 화면 캡처와 달리 앱 안에서 연속 전환하므로(콜드 재시작 없음)
      // 전환이 Flutter 내비게이션 속도(~0.3s)로 끝난다. 홍보 영상용.
      // 체류시간은 편집에서 자막·TTS를 얹을 여유를 두고 넉넉히 잡았다.
      case 'flow_discover':
        await _flowDiscover();
        break;
      case 'flow_collect':
        await _flowCollect();
        break;
      case 'flow_register':
        await _flowRegister();
        break;
      case 'flow_reels':
        await _flowReels();
        break;
      case 'flow_room':
        await _flowRoom();
        break;
      case 'flow_admin':
        await _flowAdmin();
        break;
      case 'flow_urgent':
        await _flowUrgent();
        break;
      case 'flow_recruit':
        await _flowRecruit();
        break;
      case 'flow_area':
        await _flowArea();
        break;
    }
  }

  // ── 스틸 캡처 상태 머신(모션그래픽용) ────────────────────────────
  // 에뮬레이터 실시간 녹화는 GPU 없는 CI(SwiftShader)에서 렉·타일 로딩 때문에
  // 마케팅 품질이 안 나온다. 대신 **정확한 UI 상태 스틸**을 찍고, 그 사이를
  // 앱의 실제 전환(바텀시트 슬라이드 등)으로 이어 붙여 영상을 만든다.
  // 여기서는 그 스틸 상태들을 결정적으로 만들어 준다.

  /// 스틸 세트에서 쓰는 고정 필터(찾기 스토리: 서울·성인).
  // 요일까지 걸면 결과가 1팀으로 줄어 지도에 핀 하나만 남는다 — 시연 영상에서
  // "필터로 좁혔더니 지도가 비었다"로 보인다. 지역·대상만 걸어 여러 팀이 남게 한다.
  static const _stillPreset = ClubFilter(regions: {'서울'}, targets: {'성인'});

  /// 스틸 전용 대상 클럽 — 프리셋에 걸리는 팀 우선, 없으면 급구→검증→첫 팀.
  Club? _stillClub() {
    if (_clubs.isEmpty) return null;
    for (final c in _clubs) {
      if (_stillPreset.matches(c)) return c;
    }
    for (final c in _clubs) {
      if (c.urgentActive) return c;
    }
    return _clubs.first;
  }

  /// 캡처용: 현재 화면에 떠 있는 바텀시트/상세패널의 **정확한 상단 y(디바이스 px)**.
  ///
  /// 스크린샷만으로 시트 상단을 추정하려 했으나 신뢰할 수 없었다(검증됨):
  ///  · 스크림이 화면 전체를 덮어 '차이가 생기는 첫 행'은 항상 0 이 된다.
  ///  · 밝기 프로파일도 시트 내부의 어두운 행(라벨·구분선) 때문에 튄다.
  ///  · 상세 패널은 아예 비모달이라 스크림이 없어 규칙이 또 다르다.
  /// 앱은 정확한 값을 알고 있으므로 그대로 내준다. 시트 파일은 건드리지 않고
  /// 렌더 트리에서 BottomSheet(머티리얼 공개 위젯)/MapDetailPanel 을 찾는다.
  int? _overlayTopPx() {
    // 모달 바텀시트(필터·공유)는 렌더박스가 곧 시트다.
    double? sheet;
    void visit(Element el) {
      if (el.widget is BottomSheet) {
        final ro = el.renderObject;
        if (ro is RenderBox && ro.attached && ro.hasSize) {
          final dy = ro.localToGlobal(Offset.zero).dy;
          if (sheet == null || dy < sheet!) sheet = dy;
        }
      }
      el.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);

    // 상세 패널은 화면을 채우는 Align 안에 있어 렌더박스 상단이 항상 0 이다
    // (#32에서 128 로 잡혀 detail·share 좌표가 뭉개진 원인) → 패널이 직접
    // 알려주는 detailPanelTop 을 쓴다. 모달이 위에 있으면 모달이 우선.
    final panel = detailPanelTop.value;
    final top = sheet ?? (panel >= 0 ? panel : null);
    if (top == null) return null;
    final dpr = View.of(context).devicePixelRatio;
    return (top * dpr).round();
  }

  /// 스틸 상태가 안정된 뒤 좌표를 로그로 남긴다(run_capture.sh 가 logcat 에서 수거).
  void _dumpRect(String cmd) {
    final top = _overlayTopPx();
    debugPrint('CAPTURE_RECT cmd=$cmd sheetTopPx=${top ?? -1}');
  }

  Future<void> _closeOverlays() async {
    if (!mounted) return;
    // 상세 패널은 Navigator 라우트가 아니라 detailPanel notifier 로 MapScreen Stack
    // 에서 렌더된다(상세 위에 공유·삭제확인 모달이 뜨도록 한 설계) → popUntil 로는
    // 닫히지 않는다. 캡처 #28에서 '배경만' 스틸에 상세 시트가 남아 배경 쌍이
    // 오염된 원인이 이것. notifier 를 먼저 비우고 라우트를 정리한다.
    detailPanel.value = null;
    _setTopPanel(null);
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    await Future<void>.delayed(const Duration(milliseconds: 350));
  }

  /// st_* 상태 적용. 지도 카메라는 st_club_bg 에서 한 번만 움직이고,
  /// 이후 오버레이 상태들은 카메라를 건드리지 않아 배경이 픽셀 단위로 같다.
  Future<void> _runStill(String cmd) async {
    await _applyStill(cmd);
    // 레이아웃이 안정된 뒤 오버레이 좌표를 남긴다.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;
    _dumpRect(cmd);
  }

  Future<void> _applyStill(String cmd) async {
    switch (cmd) {
      // ── 찾기 ──────────────────────────────────────────────
      case 'st_map': // 지도 기본(필터 없음)
        await _closeOverlays();
        if (!mounted) return;
        setState(() {
          _filter = const ClubFilter();
          _search.text = '';
        });
        await _refreshMarkers();
        break;

      case 'st_filter_open': // 필터 시트(미선택)
        _demoFilter(const ClubFilter());
        break;

      case 'st_filter_set': // 같은 시트, 칩 3개 선택된 상태
        await _closeOverlays();
        if (!mounted) return;
        _demoFilter(_stillPreset);
        break;

      case 'st_map_filtered': // 필터 적용된 지도
        await _closeOverlays();
        if (!mounted) return;
        setState(() {
          _filter = _stillPreset;
          _search.text = '';
        });
        await _refreshMarkers();
        _fitToFilter();
        break;

      case 'st_club_bg': // 대상 클럽으로 카메라 이동 — 시트 없음(배경 쌍)
        await _closeOverlays();
        final c = _stillClub();
        if (c != null) await _centerOnPin(c.lat, c.lng);
        break;

      case 'st_club_sheet': // 같은 카메라에 상세 시트만 얹기
        final c2 = _stillClub();
        if (c2 != null && mounted) {
          showClubDetail(
            context,
            c2,
            currentUid: _repo.currentUid,
            isAdmin: _isAdmin,
            onChanged: _load,
          );
        }
        break;

      // ── 담고 관리 ─────────────────────────────────────────
      case 'st_lunchbox_bg': // 오버레이만 걷어냄(카메라 유지)
        await _closeOverlays();
        // 도시락이 비면 화면이 휑하므로 일정 있는 팀을 시드(캡처 빌드 전용).
        try {
          final uid = await _repo.ensureUid();
          final lb = LunchboxService();
          var n = 0;
          final target = _stillClub();
          if (target != null) {
            await lb.addBookmark(uid, target.id);
            n++;
          }
          for (final x in _clubs) {
            if (n >= 4) break;
            if (target != null && x.id == target.id) continue;
            final hasSched =
                (x.schedule ?? '').isNotEmpty ||
                (x.scheduleRaw?.isNotEmpty ?? false);
            if (!hasSched) continue;
            await lb.addBookmark(uid, x.id);
            n++;
          }
        } catch (_) {}
        break;

      case 'st_lunchbox': // 도시락 모달
        if (mounted) showLunchboxSheet(context);
        break;

      case 'st_lunchbox_diet': // 도시락 모달 + 식단표 펼침
        await _closeOverlays();
        if (mounted) showLunchboxSheet(context, openDiet: true);
        break;

      // ── 자랑하기 ──────────────────────────────────────────
      case 'st_profile_bg':
        await _closeOverlays();
        try {
          await _repo.ensureUid();
        } catch (_) {}
        break;

      case 'st_profile': // 밥이름 카드
        if (mounted) showProfileSheet(context);
        break;

      case 'st_namecard': // 네임카드(도시락+시간표+QR)
        await _closeOverlays();
        if (!mounted) return;
        unawaited(
          Navigator.push(
            context,
            MaterialPageRoute<void>(builder: (_) => const ShareImageScreen()),
          ),
        );
        break;

      case 'st_share_bg': // 상세 시트만(공유 메뉴 없음) — 배경 쌍
        await _closeOverlays();
        final c3 = _stillClub();
        if (c3 != null && mounted) {
          showClubDetail(
            context,
            c3,
            currentUid: _repo.currentUid,
            isAdmin: _isAdmin,
            onChanged: _load,
          );
        }
        break;

      case 'st_share': // 상세 + 공유 메뉴
        final c4 = _stillClub();
        if (c4 != null && mounted) {
          showShareMenu(
            context,
            url: ShareService.clubUrl(c4.id),
            shareTitle: c4.name,
            onStory: () => shareStoryCard(context, StoryCardData.fromClub(c4)),
            onFeed: () => shareFeedCard(context, StoryCardData.fromClub(c4)),
            onSticker: () => saveReelFrame(
              context,
              StickerData.fromClub(c4),
              track: {'club_id': c4.id, 'via': 'menu'},
            ),
          );
        }
        break;
    }
  }

  /// 캡처 흐름 공용: n초 대기(위젯이 사라졌으면 중단).
  ///
  /// [beat] 를 주면 대기 직전에 로그로 표시를 남긴다. 후반작업(edit_reels.sh)이
  /// 자막을 붙일 지점을 여기서 가져간다. 예전엔 영상에서 장면 전환을 감지해
  /// 추정했는데, 앱의 전환이 부드러워(시트 250ms 슬라이드) 점수가 낮게 나오고
  /// 시트가 '열리는' 순간과 '화면이 바뀌는' 순간이 뒤섞여 자막이 엉뚱한 프레임에
  /// 붙었다. 언제 무엇을 보여주는지는 앱이 가장 정확히 안다.
  /// 흐름의 내용이 여기서 끝난다고 알린다. 녹화 길이는 네트워크 대기 때문에
  /// 넉넉히 잡을 수밖에 없는데, 남는 꼬리를 '마지막 자막 비트 + 여유'로
  /// 추정하면 홀드가 짧은 흐름에서 정지 화면이 길게 남는다(실측: 모으기
  /// 마지막 공유 메뉴가 8초 정지). 편집기가 이 비트에서 자른다.
  void _endFlow() {
    if (kCaptureMode) debugPrint('CAPTURE_BEAT flow_end');
  }

  Future<bool> _hold(double sec, [String? beat]) async {
    if (beat != null && kCaptureMode) debugPrint('CAPTURE_BEAT $beat');
    await Future<void>.delayed(Duration(milliseconds: (sec * 1000).round()));
    return mounted;
  }

  /// 열려 있는 시트/화면을 닫아 지도로 복귀.
  Future<void> _backToMap() async {
    if (!mounted) return;
    // 상세 패널은 라우트가 아니라 notifier 렌더 → popUntil 로 안 닫힌다(_closeOverlays 주석).
    detailPanel.value = null;
    _setTopPanel(null);
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    await _hold(0.6);
  }

  /// ① 찾기: 지도 → 필터(서울·화·성인) → 결과 → 클럽 상세 → 연락
  Future<void> _flowDiscover() async {
    // 3.5s: 이 구간에 얹히는 한국어 나레이션이 약 2.9초라 2.5s 로는 다음 줄과
    // 겹쳤다. 화면이 짧은 게 원인이므로 문구를 깎는 대신 홀드를 늘린다.
    await _hold(3.5, 'map'); // 지도 전경(전국 마커·클러스터)
    if (!mounted) return;

    // 필터 시트를 '이미 선택된' 상태로 띄운다 — 좌표 탭 없이 칩 선택이 보인다.
    // 스틸 세트와 같은 프리셋을 쓴다: 여기만 요일까지 걸려 있어 결과가 1팀으로
    // 줄었고, 스틸 영상과 녹화 영상의 내용이 서로 달라 비교가 안 됐다.
    const preset = _stillPreset;
    _demoFilter(preset);
    await _hold(4, 'filter'); // 지역·대상 칩을 읽을 시간
    if (!mounted) return;
    _setTopPanel(null); // '○곳 보기' 상당
    if (!await _hold(3, 'result')) return; // 좁혀진 결과 지도

    // 결과 중 한 팀을 열어 일정·회비·위치를 보여준다.
    final c = _clubs.where(_filter.matches).isNotEmpty
        ? _clubs.firstWhere(_filter.matches)
        : (_clubs.isNotEmpty ? _clubs.first : null);
    if (c == null) return;
    await _focusAndShowClub(c);
    if (!await _hold(4, 'detail')) return; // 상세: 일정·회비·주소·버튼
    _endFlow(); // 아래 원복은 시연이 아니라 뒷정리다 — 편집기가 여기서 자른다

    // 필터 원복(다음 캡처 오염 방지)
    await _backToMap();
    if (!mounted) return;
    setState(() {
      _filter = const ClubFilter();
      _search.text = '';
    });
    await _refreshMarkers();
  }

  /// ② 담고 관리: 클럽 상세 → 도시락 찜 → 도시락(반찬칸) → 식단표
  /// ② 모으기 — 팀 상세 → 🍱 담기 → 도시락통 → 식단표 → 명함 → 공유.
  ///
  /// 저장과 자랑을 한 편으로 묶는다. 따로 찍으면 연결이 죽는다: 명함 안의
  /// 6열 그리드가 바로 앞에서 채우는 걸 본 그 도시락인데, 두 영상으로
  /// 나누면 그 사실이 화면에서 사라진다.
  Future<void> _flowCollect() async {
    // 릴스가 붙은 팀을 고른다 — 펼쳤을 때 커버가 스쳐 지나가도록.
    final c = _clubWithReels() ?? _stillClub();
    if (c == null) return;
    await _focusAndShowClub(c);
    if (!await _hold(2.5, 'detail')) return;

    // 스크롤 다운(= 패널 펼침). 시간표·릴스 커버가 여기서 한 번 스친다.
    // 주인공은 아니라 자막을 따로 붙이지 않는다 — 릴스는 ⑤가 맡는다.
    detailPanelDemoExpand.value++;
    if (!await _hold(3.5, 'detail_more')) return;

    // 다시 접는다. 펼친 상태에선 제목줄(🍱 포함)이 화면 맨 위라 자막 띠에
    // 가려 아이콘이 바뀌는 게 안 보인다 — 담기 자막이 뜨는데 화면에는
    // 아무 일도 안 일어났다(실측: 7차 촬영본 10~13초).
    detailPanelDemoPeek.value++;
    if (!await _hold(1.5, 'detail_back')) return;

    // 다른 팀 3곳은 조용히 채워 둔다 — 반찬칸에 한 칸만 차 있으면 허전하다.
    try {
      final uid = await _repo.ensureUid();
      final lb = LunchboxService();
      var seeded = 0;
      for (final x in _clubs) {
        if (seeded >= 3) break;
        if (x.id == c.id) continue;
        final hasSched =
            (x.schedule ?? '').isNotEmpty ||
            (x.scheduleRaw?.isNotEmpty ?? false);
        if (!hasSched) continue;
        await lb.addBookmark(uid, x.id);
        seeded++;
      }
    } catch (_) {}
    if (!mounted) return;
    // 이 팀은 화면의 🍱 를 실제로 누른다. 서비스만 부르면 아이콘이 흐린 채로
    // 남고 스낵바만 떠서, 영상에선 '한 번에 도시락으로' 자막이 아무 일도
    // 일어나지 않는 화면 위에 떴다(실측: 4차 촬영본 9~12초).
    lunchboxDemoToggle.value++;
    if (!await _hold(2.5, 'saved')) return;

    await _backToMap();
    if (!mounted) return;
    showLunchboxSheet(context);
    if (!await _hold(4, 'lunchbox')) return; // 반찬칸 그리드
    // 식단표 펼치기 — 시트를 닫았다 열지 않고 실제 버튼과 같은 확장 애니메이션.
    lunchboxDietOpenSignal.value++;
    if (!await _hold(4, 'diet')) return;

    await _backToMap();
    if (!mounted) return;
    showProfileSheet(context);
    // 프로필 시트는 작은 카드 하나에 여백이라 오래 물릴 그림이 아니다.
    if (!await _hold(2.5, 'profile')) return;

    await _backToMap();
    if (!mounted) return;
    // 네임카드 — 방금 채운 도시락이 6열 그리드로 그대로 들어가 있다.
    unawaited(
      Navigator.push(
        context,
        MaterialPageRoute<void>(builder: (_) => const ShareImageScreen()),
      ),
    );
    if (!await _hold(5, 'namecard')) return;

    await _backToMap();
    if (!mounted) return;
    // 공유는 앱 안의 공유 메뉴로 끝낸다. 명함 화면의 '이미지로 공유'는
    // 안드로이드 시스템 공유 시트를 열어 — 기기마다 다르고 앱 밖이라
    // 영상에 넣을 화면이 아니다(인증 사진 선택기를 뺀 것과 같은 이유).
    await _focusAndShowClub(c);
    await _hold(1.5, 'club');
    if (!mounted) return; // 분석기는 _hold 의 반환값을 mounted 체크로 못 읽는다
    showShareMenu(
      context,
      url: ShareService.clubUrl(c.id),
      shareTitle: c.name,
      onStory: () => shareStoryCard(context, StoryCardData.fromClub(c)),
      onFeed: () => shareFeedCard(context, StoryCardData.fromClub(c)),
      onSticker: () => saveReelFrame(
        context,
        StickerData.fromClub(c),
        track: {'club_id': c.id, 'via': 'menu'},
      ),
    );
    await _hold(4, 'share');
    _endFlow();
  }

  /// 릴스가 붙은 팀. 없으면 첫 팀(커버 구간은 빈 화면이 되지만 흐름은 산다).
  Club? _clubWithReels() {
    if (_clubs.isEmpty) return null;
    for (final x in _clubs) {
      if (x.instaReels.isNotEmpty) return x;
    }
    return _clubs.first;
  }

  /// ⑤ 릴스 연동 — 링크 하나 붙이면 지도 위 상세에 커버로 뜬다.
  /// 먼저 결과(커버 카드)를 보여주고, 그 다음 붙이는 자리를 보여준다.
  /// 폼은 열기만 하고 제출하지 않는다 — 실데이터를 만들지 않는다.
  Future<void> _flowReels() async {
    await _closeOverlays();
    if (!mounted) return;
    await _hold(2, 'reels_open');

    final c = _clubWithReels();
    if (c == null) return;
    await _focusAndShowClub(c);
    if (!await _hold(2, 'reels_detail')) return;
    detailPanelDemoExpand.value++;
    if (!await _hold(4, 'reels_cover')) return;

    await _backToMap();
    if (!mounted) return;
    if (_repo.currentUid == null) return; // 폼은 로그인 필수
    final cam = await _controller?.getCameraPosition();
    if (!mounted) return;
    final center = cam?.target ?? const NLatLng(37.5559, 127.0838);
    final saved = showClubFormSheet(context, initialCenter: center);
    if (!await _hold(2, 'reels_form')) return;
    await _formStepDone('optional');
    if (!await _hold(1.5, 'reels_optional')) return;
    await _formStepDone('reel');
    if (!await _hold(3.5, 'reels_paste')) return;

    // 제출하지 않고 닫는다 — 시연이 실제 팀을 또 만들면 안 된다.
    if (mounted) Navigator.of(context).maybePop();
    unawaited(saved);
    await _hold(1.5, 'reels_close');
    await _backToMap();
    _endFlow();
  }

  /// ④ 우리 팀 등록: 등록 폼 → 주소 2가지 방법 → 제출 → 인증 신청
  ///
  /// 주소를 넣는 세 경로를 모두 보여준다.
  ///   ① 주소 직접 입력 → 🔍 검색
  ///   ② 시설 이름 → 같은 🔍 검색 (서버가 주소 0건이면 카카오 장소 검색으로 넘어간다)
  ///   ③ 지도에서 → 핀을 놓고 확정 → 주소가 역지오코딩으로 자동 입력
  Future<void> _flowRegister() async {
    await _closeOverlays();
    if (!mounted) return;
    await _hold(2, 'reg_open');

    // 등록은 로그인 필수. 캡처 계정이 로그인돼 있지 않으면 시연이 성립하지 않는다.
    if (_repo.currentUid == null) {
      _snack(t('login_required'));
      return;
    }
    final cam = await _controller?.getCameraPosition();
    if (!mounted) return;
    final center = cam?.target ?? const NLatLng(37.5559, 127.0838);
    final saved = showClubFormSheet(context, initialCenter: center);
    if (!await _hold(2, 'reg_form')) return;

    await _formStepDone('name');
    if (!await _hold(2.5, 'reg_name')) return;
    await _formStepDone('target');
    if (!await _hold(1.5, 'reg_target')) return;

    await _formStepDone('addr_type'); // ① 주소 직접 입력
    if (!await _hold(2.5, 'reg_addr_type')) return;
    await _formStepDone('addr_search'); // 응답이 올 때까지 기다린다
    if (!await _hold(2, 'reg_addr_search')) return;

    // ② 시설 이름 — 같은 검색 버튼이 서버에서 장소 검색으로 넘어간다.
    await _formStepDone('addr_place');
    if (!await _hold(2.5, 'reg_addr_place')) return;
    await _formStepDone('addr_search');
    if (!await _hold(2, 'reg_addr_place_hit')) return;

    // ③ 지도에서 — 피커는 확정 전까지 끝나지 않으므로 여기선 기다리지 않는다.
    _formStep('addr_map');
    if (!await _hold(2.5, 'reg_addr_map')) return;
    mapPickerDemoConfirm.value++; // '이 위치로'
    await _awaitStep('addr_map'); // 피커가 닫히고 주소가 채워질 때까지
    if (!await _hold(2.5, 'reg_addr_picked')) return;

    // 선택 정보(일정·회비). discover 영상이 '일정·회비·위치까지 한눈에'를 파는데
    // 등록 영상이 필수 항목만 채우면 두 편이 어긋나고, 시연으로 만든 팀도
    // 운동 시간 없는 껍데기로 지도에 남는다.
    await _formStepDone('optional');
    if (!await _hold(1.5, 'reg_optional')) return;
    await _formStepDone('schedule');
    if (!await _hold(2, 'reg_schedule')) return;
    await _formStepDone('price');
    if (!await _hold(2, 'reg_price')) return;

    _formStep('submit');
    final created = await saved;
    if (!mounted) return;
    if (created == true) await _load();
    if (!await _hold(2.5, 'reg_done')) return;

    // 방금 만든 팀을 열어 인증을 신청한다(소유자 & 미인증이라 신청 버튼이 보인다).
    if (!mounted) return;
    final mine = _clubs.where((c) => c.name == _demoClubName);
    if (mine.isEmpty) return;
    await _focusAndShowClub(mine.first);
    if (!await _hold(2, 'reg_detail')) return;
    // 인증 영역은 _ExpandReveal 안이라 펼쳐야 보인다. 접힌 채로 신청하면
    // 자막은 인증을 말하는데 화면에는 아무 일도 안 일어난다.
    detailPanelDemoExpand.value++;
    if (!await _hold(1.5, 'reg_verify')) return;
    verifyDemoApply.value++;
    // 업로드가 끝나야 '심사 중' 안내로 바뀐다. 고정 대기로는 못 맞춘다 —
    // 6초를 줘도 응답이 5.5초에 와서 지도로 돌아간 뒤에야 스낵바가 떴다.
    // 기다리는 동안 화면에는 '사진 올리는 중…' 스피너가 돌고 있다.
    await _awaitBump(verifyDemoDone);
    if (!mounted) return;
    await _hold(3.5, 'reg_verified');
    await _backToMap();
    _endFlow();
  }

  // ── 팀 쪽 기능 시연(관리자 신청·게스트 급구·식구 모집)과 '여기 자리 있어요?' ──
  // 실데이터를 그대로 쓴다: 신청 문서·급구·식구 모집이 실제로 올라간다. 그래서
  // 올린 것은 같은 흐름 안에서 내린다(급구·식구 모집). 관리자 신청은 운영자에게
  // 카톡 알림이 가므로 촬영 뒤 운영자가 거절해 정리한다.

  /// 관리자 신청 시연 대상 — 캡처 계정이 관리자가 아니고 정원(3명)이 남은 팀.
  /// 다른 편의 팀(_stillClub)과 같으면 좋다. 없으면 인증팀 → 아무 팀.
  Club? _adminDemoClub() {
    final uid = _repo.currentUid;
    bool ok(Club c) => adminRequestBlockReason(c, uid) == null;
    final s = _stillClub();
    if (s != null && ok(s)) return s;
    for (final c in _clubs) {
      if (c.isVerified && ok(c)) return c;
    }
    for (final c in _clubs) {
      if (ok(c)) return c;
    }
    return null;
  }

  /// 캡처 계정이 관리자인 팀(급구는 인증팀만). 인증팀 → 등록 시연 팀 이름 순으로 고른다.
  /// 등록 흐름은 돌 때마다 미인증 '누룽지 배구클럽'을 새로 만든다 — 같은 이름이 둘이면
  /// 인증된 쪽을 골라야 급구까지 보인다.
  Club? _ownDemoClub({required bool needVerified}) {
    final uid = _repo.currentUid;
    final mine = _clubs.where((c) => canManageClub(c, uid)).toList();
    int rank(Club c) =>
        (c.isVerified ? 0 : 2) + (c.name == _demoClubName ? 0 : 1);
    mine.sort((a, b) => rank(a).compareTo(rank(b)));
    for (final c in mine) {
      if (!needVerified || c.isVerified) return c;
    }
    return null;
  }

  Club _fresh(Club c) => _clubs.where((x) => x.id == c.id).firstOrNull ?? c;

  /// 시트가 닫히길 기다린다 — 저장이 실패하면 시트가 떠 있으니 끝까지 기다리지 않는다.
  Future<void> _awaitSheet(Future<bool> sheet, {double timeout = 20}) =>
      sheet.timeout(
        Duration(milliseconds: (timeout * 1000).round()),
        onTimeout: () => false,
      );

  /// 펼친 상세를 맨 아래로 — 관리자 영역·급구·식구 모집 버튼이 본문 끝에 있다.
  Future<bool> _showDetailBottom(String beat) async {
    detailPanelDemoExpand.value++;
    if (!await _hold(1.2)) return false;
    detailPanelDemoScrollEnd.value++;
    return _hold(2.5, beat);
  }

  /// 🍚 여기 자리 있어요? — 지도의 띠 → 목록(종류·날짜 칩) → 한 줄 → 그 팀 상세,
  /// 그리고 필터의 '🍚 식구 모집' 칩.
  /// 목록이 비지 않게 내 팀에 게스트 급구·식구 모집(맛보기)을 조용히 올렸다가
  /// 끝에서 내린다(시연이 실데이터를 남기지 않게).
  Future<void> _flowRoom() async {
    await _closeOverlays();
    if (!mounted) return;
    final svc = UrgentService();
    final own = _ownDemoClub(needVerified: false);
    var urgentUp = false, recruitUp = false;
    if (own != null) {
      if (own.isVerified) {
        final events = (own.scheduleRaw?.isNotEmpty ?? false)
            ? eventsFromRaw(own.scheduleRaw, overnight: true)
            : eventsFromText(own.schedule, overnight: true);
        final next = nextSessions(events, DateTime.now());
        if (next.isNotEmpty) {
          urgentUp =
              await svc.post(own.id, next.first.end, kUrgentDemoMsg) == null;
        }
      }
      try {
        await svc.setRecruiting(
          own.id,
          on: true,
          msg: kRecruitDemoMsg,
          dropIn: true,
        );
        recruitUp = true;
      } catch (e) {
        debugPrint('CAPTURE_ERROR room recruit: $e');
      }
      await _load();
    }
    if (!await _hold(3.5, 'rm_strip')) return; // 위쪽 한 줄 아래 자리 띠
    _openRoom();
    if (!await _hold(3.5, 'rm_sheet')) return; // 종류·날짜 칩 + 날짜별 목록
    // 종류 하나만 켠다 — 방금 올린 게스트 급구가 있으면 그것, 없으면 맛보기.
    final kind = urgentUp ? kTwGuest : (recruitUp ? kTwDropIn : null);
    if (kind != null) {
      roomDemo.value = 'kind:$kind';
      if (!await _hold(2.5, 'rm_kind')) return;
    }
    roomDemo.value = 'day:first';
    if (!await _hold(2.5, 'rm_day')) return;
    roomDemo.value = 'open';
    if (!await _hold(3.5, 'rm_open')) return; // 그 팀 상세

    // 필터의 '🍚 식구 모집' 칩 — 모집 중인 팀만 남는다.
    await _backToMap();
    if (!mounted) return;
    _onTab('clubs');
    const preset = ClubFilter(recruitingOnly: true);
    _demoFilter(preset);
    await _hold(3, 'rm_filter');
    if (!mounted) return; // 분석기는 _hold 의 반환값을 mounted 체크로 못 읽는다
    _setTopPanel(null); // '○곳 보기' 상당
    await _hold(3, 'rm_filtered');
    _endFlow(); // 아래는 뒷정리 — 편집기가 여기서 자른다

    await _backToMap();
    if (!mounted) return;
    setState(() => _filter = const ClubFilter());
    if (own != null) {
      try {
        if (urgentUp) await svc.turnOff(own.id);
        if (recruitUp) await svc.setRecruiting(own.id, on: false);
      } catch (e) {
        debugPrint('CAPTURE_ERROR room cleanup: $e');
      }
    }
    await _load();
  }

  /// 🙋 관리자 신청 — 팀 상세 맨 아래 → 신청 버튼 → 사진 안내 창 → 신청 → 확인 중.
  /// 신청 문서는 실제로 만들어진다(운영자 카톡 알림). 촬영 뒤 운영자가 거절해 정리한다.
  Future<void> _flowAdmin() async {
    await _closeOverlays();
    if (!mounted) return;
    final c = _adminDemoClub();
    if (c == null) {
      debugPrint('CAPTURE_ERROR admin: 신청할 수 있는 팀이 없다');
      return;
    }
    await _focusAndShowClub(c);
    if (!await _hold(2, 'ad_detail')) return;
    if (!await _showDetailBottom('ad_button')) return; // 관리자 n/3명 + 🙋 신청
    adminDemoApply.value++;
    if (!await _hold(4.5, 'ad_guide')) return; // 어떤 사진을 올리면 되는지
    final done = _awaitBump(adminDemoDone, timeout: 25);
    adminDemoConfirm.value++;
    await _hold(0.8, 'ad_uploading'); // '사진 올리는 중…'
    await done;
    if (!mounted) return;
    await _hold(3.5, 'ad_pending'); // ⏳ 관리자 신청을 확인하고 있어요
    await _backToMap();
    _endFlow();
  }

  /// 🔥 게스트 급구 — 내 인증팀 상세 → 올리기 → 회차 칩·문구 → 지도(빨간 핀·🔥 이름표·
  /// 자리 띠) → 상세 배너(마감 시각) → 수정·내리기 → 내리기.
  Future<void> _flowUrgent() async {
    await _closeOverlays();
    if (!mounted) return;
    final c = _ownDemoClub(needVerified: true);
    if (c == null) {
      debugPrint('CAPTURE_ERROR urgent: 이 계정이 관리자인 인증팀이 없다');
      return;
    }
    final svc = UrgentService();
    await _focusAndShowClub(c);
    if (!await _hold(2, 'ug_detail')) return;
    if (!await _showDetailBottom('ug_button')) return; // 🔥 게스트 급구 올리기
    if (!mounted) return;
    var saved = false;
    final sheet = showUrgentSheet(
      context,
      c,
      post: (until, msg) async {
        final err = await svc.post(c.id, until, msg);
        if (err == null) saved = true;
        return err;
      },
    );
    if (!await _hold(3, 'ug_sheet')) return; // 언제 운동에 필요해요? — 회차 칩
    urgentDemoType.value++;
    if (!await _hold(kUrgentDemoMsg.length * 0.07 + 0.3, 'ug_typing')) return;
    if (!await _hold(1.8, 'ug_typed')) return;
    urgentDemoSubmit.value++;
    await _awaitSheet(sheet);
    if (!mounted) return;
    if (!saved) {
      debugPrint('CAPTURE_ERROR urgent: 급구를 올리지 못했다');
      await _backToMap();
      return;
    }
    _snack(t('cd_urgent_posted'));
    await _backToMap();
    await _load();
    if (!await _hold(3.5, 'ug_map')) return; // 빨간 핀·🔥 이름표·띠 맨 앞 🔥
    await _focusAndShowClub(_fresh(c));
    if (!await _hold(3, 'ug_banner')) return; // 🔥 게스트 급구 배너 + 마감 시각
    if (!await _showDetailBottom('ug_manage')) return; // 수정 · 내리기
    try {
      await svc.turnOff(c.id); // '게스트 급구 내리기'와 같은 일
    } catch (e) {
      debugPrint('CAPTURE_ERROR urgent off: $e');
    }
    _snack(t('cd_urgent_closed'));
    await _backToMap();
    await _load();
    await _hold(2.5, 'ug_closed');
    _endFlow();
  }

  /// 🍚 식구 모집 + 🥄 맛보기 — 내 팀 상세 → 시작 → 문구·맛보기 → 지도(🍚🥄 이름표) →
  /// 상세 초록 배너 → 수정·마감 → 마감. 인증은 필요 없다.
  Future<void> _flowRecruit() async {
    await _closeOverlays();
    if (!mounted) return;
    final c = _ownDemoClub(needVerified: false);
    if (c == null) {
      debugPrint('CAPTURE_ERROR recruit: 이 계정이 관리자인 팀이 없다');
      return;
    }
    final svc = UrgentService();
    await _focusAndShowClub(c);
    if (!await _hold(2, 'rc_detail')) return;
    if (!await _showDetailBottom('rc_button')) return; // 🍚 식구 모집 시작 + 60일 안내
    if (!mounted) return;
    var saved = false;
    final sheet = showRecruitSheet(
      context,
      c,
      save: (msg, dropIn) async {
        try {
          await svc.setRecruiting(c.id, on: true, msg: msg, dropIn: dropIn);
          saved = true;
          return null;
        } catch (e) {
          debugPrint('CAPTURE_ERROR recruit save: $e');
          return t('cd_update_error');
        }
      },
    );
    if (!await _hold(2.5, 'rc_sheet')) return;
    recruitDemoFill.value++; // 문구를 치고 나서 맛보기 체크
    if (!await _hold(kRecruitDemoMsg.length * 0.07 + 0.3, 'rc_typing')) return;
    if (!await _hold(2, 'rc_filled')) return;
    recruitDemoSubmit.value++;
    await _awaitSheet(sheet);
    if (!mounted) return;
    if (!saved) {
      debugPrint('CAPTURE_ERROR recruit: 식구 모집을 올리지 못했다');
      await _backToMap();
      return;
    }
    _snack(t('rc_saved'));
    await _backToMap();
    await _load();
    if (!await _hold(3, 'rc_map')) return; // 🍚🥄 이름표
    await _focusAndShowClub(_fresh(c));
    if (!await _hold(3.5, 'rc_banner')) return; // 초록 배너 + 🥄 맛보기 환영
    if (!await _showDetailBottom('rc_manage')) return; // 수정 · 마감
    try {
      await svc.setRecruiting(c.id, on: false); // '식구 모집 마감'과 같은 일
    } catch (e) {
      debugPrint('CAPTURE_ERROR recruit off: $e');
    }
    _snack(t('rc_closed'));
    await _backToMap();
    await _load();
    await _hold(2.5, 'rc_closed');
    _endFlow();
  }

  /// 📍 대략적인 위치만 공개 — 등록 폼에서 체크(설명 펼침) → 지도의 동네 범위 원 →
  /// 상세의 '대략 위치' 안내. 대략 위치 팀이 실데이터에 없을 수 있어 시연 팀을 실제로
  /// 등록했다가 끝에서 지운다(같은 이름이라도 이 흐름이 만든 대략 위치 팀만).
  Future<void> _flowArea() async {
    await _closeOverlays();
    if (!mounted) return;
    await _hold(2, 'ar_open');
    if (_repo.currentUid == null) {
      _snack(t('login_required'));
      return;
    }
    final cam = await _controller?.getCameraPosition();
    if (!mounted) return;
    final center = cam?.target ?? const NLatLng(37.5559, 127.0838);
    final saved = showClubFormSheet(context, initialCenter: center);
    if (!await _hold(1.5, 'ar_form')) return;
    await _formStepDone('name');
    await _formStepDone('target');
    await _formStepDone('addr_place'); // 체육관 이름만 쳐도 된다
    if (!await _hold(1.5, 'ar_addr')) return;
    await _formStepDone('addr_search');
    if (!await _hold(2, 'ar_addr_hit')) return;
    await _formStepDone('area_only');
    if (!await _hold(4.5, 'ar_checked')) return; // 동네 범위·시군구까지·세부 위치 비공개
    _formStep('submit');
    // 주소 검색으로 찾은 위치는 저장 전에 '여기가 맞나요?' 로 확인받는다(웹과 같음).
    // 확인 지도가 뜰 시간을 두고 '네, 여기예요' 를 누른다.
    if (!await _hold(2.5, 'ar_confirm')) return;
    mapPickerDemoConfirm.value++;
    final created = await saved;
    if (!mounted) return;
    if (created == true) await _load();
    final uid = _repo.currentUid;
    final mine = _clubs
        .where(
          (c) =>
              isAreaOnly(c) && c.name == _demoClubName && canManageClub(c, uid),
        )
        .firstOrNull;
    if (mine == null) {
      debugPrint('CAPTURE_ERROR area: 등록한 대략 위치 팀을 못 찾았다');
      return;
    }
    // 범위 원(반지름 kAreaCircleRadius)이 화면 안에 다 들어오는 축척으로 본다. 상세용
    // 확대 축척이면 원이 화면보다 커서 지도 전체가 옅게 칠해질 뿐 테두리가 안 보였다.
    try {
      await _controller?.updateCamera(
        NCameraUpdate.scrollAndZoomTo(
          target: NLatLng(mine.lat!, mine.lng!),
          zoom: 14.3,
        ),
      );
    } catch (_) {}
    if (!await _hold(3.5, 'ar_map')) return; // 핀 + 동네 범위 원
    if (!mounted) return;
    showClubDetail(
      context,
      mine,
      currentUid: uid,
      isAdmin: _isAdmin,
      onChanged: _load,
    );
    await _hold(4, 'ar_detail'); // '대략 위치' 안내 + 시·군·구까지만 보이는 주소
    _endFlow(); // 아래는 뒷정리

    await _backToMap();
    try {
      await _repo.deleteClub(mine.id);
    } catch (e) {
      debugPrint('CAPTURE_ERROR area delete: $e');
    }
    await _load();
  }

  /// 등록 폼 시연이 만드는 팀 이름 — 인증 단계에서 다시 찾을 때 쓴다.
  /// club_form_screen 의 _demoStep('name') 과 같아야 한다.
  static const _demoClubName = '누룽지 배구클럽';

  /// 단계가 끝날 때까지 기다린다. 지오코딩·저장은 네트워크라 몇 초가 걸릴지
  /// 알 수 없고, 고정 대기로 넘어가면 늦게 도착한 결과가 다음 단계의 입력을
  /// 덮어쓴다(실측: 지오코딩 5초 vs 대기 2.5초 → 시설 이름이 지워졌다).
  /// 응답이 끝내 안 오면 timeout 후 진행한다 — 시연이 멈추는 것보단 낫다.
  /// 카운터가 올라갈 때까지 기다린다(타임아웃이면 그냥 진행).
  Future<void> _awaitBump(ValueNotifier<int> n, {double timeout = 20}) async {
    final start = n.value;
    final done = Completer<void>();
    void listener() {
      if (n.value != start && !done.isCompleted) done.complete();
    }

    n.addListener(listener);
    try {
      await done.future.timeout(
        Duration(milliseconds: (timeout * 1000).round()),
        onTimeout: () {},
      );
    } finally {
      n.removeListener(listener);
    }
  }

  Future<void> _awaitStep(String step, {double timeout = 15}) async {
    final done = Completer<void>();
    void listener() {
      if (clubFormDemoDone.value.split(':').first == step &&
          !done.isCompleted) {
        done.complete();
      }
    }

    clubFormDemoDone.addListener(listener);
    try {
      await done.future.timeout(
        Duration(milliseconds: (timeout * 1000).round()),
        onTimeout: () {},
      );
    } finally {
      clubFormDemoDone.removeListener(listener);
    }
  }

  /// 단계를 시작하고 끝날 때까지 기다린다.
  Future<void> _formStepDone(String s) async {
    final wait = _awaitStep(s);
    _formStep(s);
    await wait;
  }

  int _demoSeq = 0;
  // 같은 단계를 연달아 부를 수 있어야 해서 일련번호를 붙인다(ValueNotifier 는
  // 같은 값이면 알리지 않는다).
  void _formStep(String s) => clubFormDemo.value = '$s:${++_demoSeq}';

  Future<void> _focusAndShowSpot(PickupSpot spot) async {
    _centerOnPinAfterSheet(spot.lat, spot.lng); // 카메라와 상세를 함께(동호회와 같음)
    if (!mounted) return;
    _selectSpot(spot);
  }

  // 목록 시트를 상세 모드로. view_pickup은 여기서 한 번만(본문 빌더는 리빌드마다 불림).
  void _selectSpot(PickupSpot spot) {
    // has_reel(1/0): 릴스 유무별 전환 비교용(웹 pickup-detail.js와 동일 스키마).
    Track.event('view_pickup', {
      'id': spot.id,
      'has_reel': spot.instaReels.isNotEmpty ? 1 : 0,
    });
    setState(() => _selectedSpot = spot);
  }

  void _closeSpot() {
    if (_selectedSpot == null) return;
    setState(() => _selectedSpot = null);
  }

  // 줌 변경 후: 데드밴드(히스테리시스)로 라벨 on/off 결정 → 넘나들면 in-place로 아이콘만 교체.
  void _onCameraIdle() async {
    final cam = await _controller?.getCameraPosition();
    if (cam == null || !mounted) return;
    final z = cam.zoom;
    final show = _labelState(z, 0, _showLabels);
    final showUrgent = _labelState(z, _urgentLabelZoomDelta, _showUrgentLabels);
    final normalChanged = show != _showLabels;
    final urgentChanged = showUrgent != _showUrgentLabels;
    if (normalChanged || urgentChanged) {
      _showLabels = show;
      _showUrgentLabels = showUrgent;
      // 발견 층은 새 이름표 단계로 다시 그리고(페이드), 급구는 제자리 교체 — map_marker_layers.dart
      _refreshMarkers(fade: normalChanged);
    }
  }

  // 데드밴드 판정: [delta] 만큼 낮춘 경계로 켜기/끄기, 사이 구간은 [current] 유지.
  static bool _labelState(double z, double delta, bool current) {
    if (z >= _labelZoomShow - delta) return true;
    if (z < _labelZoomHide - delta) return false;
    return current; // 경계 사이 → 현 상태 유지(미세 줌 thrash 방지)
  }

  // 두 좌표 간 근사 거리(m) — 작은 범위라 equirectangular 근사로 충분(haversine 불필요).
  static double _approxMeters(NLatLng a, NLatLng b) {
    const r = 6378137.0; // 지구 반경
    final dLat = (b.latitude - a.latitude) * math.pi / 180;
    final dLng = (b.longitude - a.longitude) * math.pi / 180;
    final mLat = (a.latitude + b.latitude) / 2 * math.pi / 180;
    final x = dLng * math.cos(mLat);
    return math.sqrt(dLat * dLat + x * x) * r;
  }

  // 마커 롱프레스(인스타 피드 '꾹 누르기'): 누른 지점 근처 가장 가까운 마커를 찾아
  // 릴스가 있으면 배경 블러 + 릴스 크게 미리보기. flutter_naver_map은 마커별 롱프레스
  // 콜백이 없어 지도 onMapLongTapped + 최근접 마커로 우회(핀을 정확히 누를 필요 없음).
  Future<void> _onMapLongTapped(NPoint point, NLatLng latLng) async {
    final c = _controller;
    if (c == null) return;
    double zoom = 14;
    try {
      final cam = await c.getCameraPosition();
      zoom = cam.zoom;
    } catch (_) {}
    if (!mounted) return;
    // 화면상 ~52px 반경 안에서만 인식 → 줌 기준 m/px로 환산해 거리 임계로 사용(줌 무관).
    final mpp =
        156543.03392 *
        math.cos(latLng.latitude * math.pi / 180) /
        math.pow(2, zoom);
    final thresholdM = 52 * mpp;

    String? title;
    String? reel;
    String? cover;
    String? peekId;
    String marks = '';
    double best = double.infinity;
    if (_tab == 'clubs') {
      for (final club in _clubs.where(_filter.matches)) {
        if (club.lat == null || club.lng == null) continue;
        final d = _approxMeters(latLng, NLatLng(club.lat!, club.lng!));
        if (d < best) {
          best = d;
          title = club.name;
          reel = club.instaReels.isNotEmpty ? club.instaReels.first : null;
          cover = club.instaReelCovers[Sanitize.instaReelCode(reel) ?? ''];
          peekId = club.id;
          marks = clubMarks(club);
        }
      }
    } else {
      for (final spot in _visibleSpots()) {
        if (spot.lat == null || spot.lng == null) continue;
        final d = _approxMeters(latLng, NLatLng(spot.lat!, spot.lng!));
        if (d < best) {
          best = d;
          title = spot.title;
          reel = spot.instaReels.isNotEmpty ? spot.instaReels.first : null;
          cover = spot.instaReelCovers[Sanitize.instaReelCode(reel) ?? ''];
          peekId = spot.id;
          marks = '';
        }
      }
    }
    if (title == null || best > thresholdM) return; // 근처에 마커 없음
    if (reel == null) {
      _snack(t('reel_peek_none'));
      return;
    }
    Track.event('reel_peek', {'tab': _tab});
    HapticFeedback.mediumImpact(); // 길게 누른 게 먹혔다는 신호. 휴대폰의 터치 진동 설정을 따른다
    setState(
      () => _reelPeek = _ReelPeek(
        title: title!,
        reel: reel!,
        cover: cover,
        id: peekId ?? '',
        marks: marks,
      ),
    );
  }

  void _snack(String msg) {
    if (!mounted) return;
    // 캡처 영상은 9:16 으로 잘려 화면 맨 아래(약 330px)가 빠진다. 기본 위치의
    // 스낵바는 정확히 그 잘린 영역에 떠서 영상에는 아예 안 보인다 — 도시락에
    // 담긴 사실이 화면에 드러나지 않았다. 캡처 빌드에서만 크롭 안쪽으로 띄운다.
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        // 모양·떠 있는 방식은 theme.dart snackBarTheme(웹 토스트와 같음)
        margin: kCaptureMode
            ? const EdgeInsets.only(left: 24, right: 24, bottom: 180)
            : null,
      ),
    );
  }

  /// 지금 탭·필터·줌 이름표 단계로 장면을 만들어 지도에 반영한다. 지도에 다 올라간 뒤 끝난다.
  Future<void> _refreshMarkers({bool fade = false}) {
    final scene = _tab == 'clubs'
        ? clubScene(_clubs, _filter)
        : spotScene(_visibleSpots());
    return _layers.apply(
      scene,
      labels: _showLabels,
      urgentLabels: _showUrgentLabels,
      fade: fade,
    );
  }

  // 핀 탭 → 최신 목록에서 찾아 상세로(장면은 id 만 들고 있다).
  void _onMarkerTap(MarkerSpec m) {
    if (m.isClub) {
      final c = _clubs.where((c) => c.id == m.refId).firstOrNull;
      if (c != null) unawaited(_focusAndShowClub(c));
    } else {
      final s = _spots.where((s) => s.id == m.refId).firstOrNull;
      if (s != null) unawaited(_focusAndShowSpot(s));
    }
  }

  void _onTab(String t) {
    if (_tab == t) return;
    setState(() {
      _tab = t;
      _reelPeek = null; // 탭 전환: 이전 탭의 오버레이 정리
      _selectedSpot = null; // 픽업으로 돌아왔을 때 이전 상세가 아니라 목록부터
    });
    detailPanel.value = null; // 이전 탭 항목의 상세 패널 닫기
    Track.event('switch_tab', {'tab': t});
    _refreshMarkers();
  }

  // ＋등록: 활성 탭에 따라 픽업/동호회 폼. 등록 성공 시 데이터 재로딩→마커 갱신.
  /// 안치기 화면 열기. 로컬 도구라 로그인 게이트가 없다.
  void _openAnchigi() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AnchigiScreen()),
    );
  }

  Future<void> _openRegister() async {
    // 팀 등록은 웹과 같이 폼부터 연다. 로그인은 제출할 때 폼이 요구하고,
    // 로그인하면 쓴 내용 그대로 이어서 등록한다(club_form_screen _submit).
    // 픽업은 무로그인(익명) 허용.
    final wasLoggedIn = _repo.currentUid != null && !_repo.isAnonymous;
    // 현재 지도 중심을 피커 초기 위치로 (없으면 폼 기본값 사용)
    final cam = await _controller?.getCameraPosition();
    if (!mounted) return;
    final center = cam?.target ?? const NLatLng(37.5559, 127.0838);
    // 풀스크린 라우트 대신 지도 위 모달 시트(웹 등록 팝업 동작 대응).
    final created = await (_tab == 'pickup'
        ? showPickupFormSheet(context, initialCenter: center)
        : showClubFormSheet(context, initialCenter: center));
    // 폼 안에서 로그인했으면 관리자 상태를 갱신(_ensureLogin 과 같은 처리)
    if (!wasLoggedIn && _repo.currentUid != null) {
      _repo
          .isAdmin()
          .then((v) {
            if (mounted && v != _isAdmin) setState(() => _isAdmin = v);
          })
          .catchError((_) {});
    }
    if (created == true) await _load();
  }

  // 검색 창 안의 조건 칸에서 골랐다 → 바로 지도에 반영
  void _onFilter(ClubFilter f) {
    setState(() => _filter = f);
    if (_search.text != f.keyword) _search.text = f.keyword; // 초기화는 검색어도 지운다
    _applySoon(const Duration(milliseconds: 60));
  }

  /// 캡처용: 검색 창을 조건 칸까지 펼쳐 [f] 를 고른 모습으로.
  void _demoFilter(ClubFilter f) {
    _setTopPanel(TopPanel.search);
    setState(() => _filterOpen = true);
    _onFilter(f);
  }

  // 6인제(외국인 교두보)·요일("무슨 요일에 할 곳?")이 실제로 쓰이는지. 웹 filters.js trackFilters 와 같은 스키마.
  void _trackFilter() => Track.event('filter_apply', {
    'scope': 'club',
    'region': _filter.regions.join(','),
    'day': _filter.days.join(','),
    'target': _filter.targets.join(','),
    'six': _filter.targets.contains('6인제') ? 1 : 0,
    'has_keyword': _filter.keyword.trim().isNotEmpty ? 1 : 0,
    'urgent': _filter.urgentOnly ? 1 : 0,
    'recruiting': _filter.recruitingOnly ? 1 : 0,
  });

  String _chipKey() => [
    ..._filter.regions,
    ..._filter.days,
    ..._filter.targets,
    _filter.urgentOnly,
    _filter.recruitingOnly,
  ].join(',');

  // 필터/검색 활성 시 결과가 다 보이게 카메라 맞춤 (웹 map.setBounds 대응)
  void _fitToFilter() {
    // 캡처: 카메라를 옮기면 (a) 고배율 타일이 안 오고 (b) '필터 적용' 스틸의 배경이
    // 지도 스틸과 달라져 디졸브가 어색해진다. 같은 화면에서 마커만 줄어드는 게 낫다.
    if (kCaptureLowGpu) return;
    if (_tab != 'clubs' || _filter.isEmpty) return;
    final pts = <NLatLng>[];
    for (final club in _clubs.where(_filter.matches)) {
      if (club.lat != null && club.lng != null) {
        pts.add(NLatLng(club.lat!, club.lng!));
      }
    }
    if (pts.isEmpty) return;
    try {
      // 결과가 1곳이거나 아주 좁게 모여 있으면 fitBounds 가 최대 축척까지 확대한다.
      // 그 배율에는 타일이 없어 지도가 통째로 빈 연녹색이 된다(축척 2m). 필터를
      // 좁힐수록 지도가 사라지는 셈이라 실사용에서도 버그다 → 고정 축척으로 대체.
      double minLat = pts.first.latitude, maxLat = minLat;
      double minLng = pts.first.longitude, maxLng = minLng;
      for (final p in pts) {
        minLat = math.min(minLat, p.latitude);
        maxLat = math.max(maxLat, p.latitude);
        minLng = math.min(minLng, p.longitude);
        maxLng = math.max(maxLng, p.longitude);
      }
      final span = math.max(maxLat - minLat, maxLng - minLng);
      if (span < _minFitSpanDeg) {
        _controller?.updateCamera(
          NCameraUpdate.scrollAndZoomTo(
            target: NLatLng((minLat + maxLat) / 2, (minLng + maxLng) / 2),
            zoom: _focusZoom,
          ),
        );
        return;
      }
      final bounds = NLatLngBounds.from(pts);
      _controller?.updateCamera(
        NCameraUpdate.fitBounds(bounds, padding: const EdgeInsets.all(64)),
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final roomItems = _roomItems; // 🍚 여기 자리 있어요? — 자리 띠·아래 칸 자리 계산
    final below =
        topBarBottom(strip: _stripOn && roomItems.isNotEmpty) +
        12; // 위쪽 줄 바로 아래 칸
    // 시스템 뒤로가기: 인앱 오버레이(릴스 피크 → 상세 패널 → 픽업 상세)를 먼저 닫고, 없을 때만 앱 종료.
    // (상세 패널·피크는 route가 아닌 Stack 오버레이라 처리 없인 back이 곧장 앱을 종료함)
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_reelPeek != null) {
          setState(() => _reelPeek = null);
        } else if (detailPanel.value != null) {
          // 내려가는 모션으로 닫는다(M01). 패널 상태가 없으면 바로 걷는다
          if (!closeDetailPanelAnimated()) detailPanel.value = null;
        } else if (_topPanel != null) {
          _setTopPanel(null);
        } else if (_selectedSpot != null) {
          _closeSpot(); // 픽업 상세 → 목록으로(웹 '← 목록으로'와 같음)
        } else {
          // 실수 종료 방지: 2초 안에 한 번 더 눌러야 종료
          final now = DateTime.now();
          if (_lastBackPress != null &&
              now.difference(_lastBackPress!) < const Duration(seconds: 2)) {
            SystemNavigator.pop();
          } else {
            _lastBackPress = now;
            _snack(t('back_exit_hint'));
          }
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: false, // 키보드에 지도(플랫폼뷰) 리사이즈 방지
        body: SafeArea(
          child: Stack(
            children: [
              NaverMap(
                options: const NaverMapViewOptions(
                  initialCameraPosition: NCameraPosition(
                    target: NLatLng(37.5559, 127.0838),
                    zoom: 10.5,
                  ),
                  locationButtonEnable: false, // 커스텀 📍 FAB 사용
                ),
                clusterOptions: NaverMapClusteringOptions(
                  clusterMarkerBuilder: (info, clusterMarker) {
                    if (_clusterIcon != null) {
                      clusterMarker.setIcon(_clusterIcon);
                    }
                    clusterMarker.setIsFlat(true);
                    clusterMarker.setCaption(
                      NOverlayCaption(
                        text: info.size.toString(),
                        textSize: 15,
                        color: NurungjiColors.dark,
                        haloColor: NurungjiColors.yellow,
                      ),
                    );
                  },
                ),
                onMapReady: (controller) async {
                  _controller = controller;
                  await _ensureClusterIcon();
                  await _enableMyLocation();
                  await _showNearTarget(); // 핀을 올리기 전에
                  // 묶음 아이콘이 준비된 뒤에 붙인다. 붙기 전에 온 마지막 장면을 그때 그린다
                  _layers.attach(NaverMarkerSink(controller));
                  _refreshMarkers();
                },
                // 줌이 임계를 넘나들면 이름 알약 표시/숨김 전환(스테이지 2↔3)
                onCameraIdle: _onCameraIdle,
                // 마커 꾹 누르기 → 배경 블러 + 릴스 미리보기(인스타 피드 느낌)
                onMapLongTapped: _onMapLongTapped,
              ),
              // 검색·필터 결과 0 — 지도가 왜 비었는지 + '필터 지우기'(웹 #emptyResult, U13)
              if (_noFilterResult)
                Positioned(
                  top: below,
                  left: 16,
                  right: 16,
                  child: Center(child: _emptyResult()),
                ),
              // 플로팅 FAB (design §2.4): 좌(도시락/프로필) · 우(등록/내위치)
              // 픽업 탭: 도시락/프로필(로그인 기능)은 숨기고(웹 parity),
              // 등록/내위치는 항상 노출하되 목록 시트 peek 위로 올린다.
              if (_tab != 'pickup') ...[
                Positioned(
                  key: lunchboxFabKey,
                  left: 15,
                  bottom: 95,
                  child: _fab(
                    '🍱',
                    t('fab_lunchbox'),
                    _openLunchbox,
                    emojiSize: 26,
                  ),
                ),
                Positioned(
                  key: profileFabKey,
                  left: 15,
                  bottom: 30,
                  child: _profileFab(),
                ),
              ] else
                // 안치기: 픽업(번개) 탭에서만 여는 로컬 배치 도구. 로그인 불필요.
                // 오른쪽 FAB과 같은 높이로 올려 목록 시트에 덮이지 않게 한다.
                Positioned(
                  left: 15,
                  bottom: _pkFabBottom(context),
                  child: _fab('🏐', t('ag_title'), _openAnchigi, emojiSize: 26),
                ),
              Positioned(
                right: 15,
                bottom: _tab == 'pickup' ? _pkFabBottom(context) + 62 : 92,
                child: _fab(
                  '📝',
                  t('fab_register'),
                  _openRegister,
                  bg: const Color(0xF2FAC710),
                  emojiSize: 24,
                  glow: true,
                ),
              ), // 등록 = 브랜드 옐로
              Positioned(
                right: 15,
                bottom: _tab == 'pickup' ? _pkFabBottom(context) : 30,
                child: _fab('📍', t('fab_my_location'), _moveToMe),
              ),
              // 위쪽 한 줄. 창이 펴져 있을 때만 픽업 목록 시트보다 위에 온다
              if (_topPanel == null) _topBar(roomItems),
              // 픽업 목록: 지도·마커와 공존하는 드래그 시트. Align 기반이라 시트 위쪽
              // 터치는 지도로 통과되고, 드래그 상태는 위젯이 자체 관리(부드러움).
              // FAB(먼저 그림)는 시트가 peek 위로 확장되면 단색 시트에 덮인다.
              if (_tab == 'pickup')
                Positioned.fill(
                  child: PickupListSheet(
                    spots: _visibleSpots(),
                    onTap: _focusAndShowSpot,
                    onInstaTap: _openSpotInsta,
                    header: _pickupHeader(),
                    detailId: _selectedSpot?.id,
                    detail: _selectedSpot == null
                        ? null
                        : spotDetailBody(
                            context,
                            _selectedSpot!,
                            close: _closeSpot,
                            currentUid: _repo.currentUid,
                            isAdmin: _isAdmin,
                            onChanged: _load,
                          ),
                    onBack: _closeSpot,
                  ),
                ),
              if (_topPanel != null) _topBar(roomItems),
              if (_error != null)
                Positioned(bottom: 90, left: 90, right: 90, child: _errorBox()),
              // 상세 패널(비모달) — Stack의 일부라 상세에서 띄우는 모달(공유 등)이 그 위에 뜸.
              ValueListenableBuilder<Widget?>(
                valueListenable: detailPanel,
                builder: (_, panel, _) => panel ?? const SizedBox.shrink(),
              ),
              // 마커 롱프레스 릴스 미리보기(최상단) — 배경 블러 + 릴스 크게.
              if (_reelPeek != null)
                Positioned.fill(
                  child: _ReelPeekOverlay(
                    data: _reelPeek!,
                    onClose: () => setState(() => _reelPeek = null),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // 플로팅 글래스 FAB (이모지) — 누르면 spring 축소.
  /// 🍚 버블 + 받은 밥친구 신청 수 배지.
  // 🍚 버블: 받은 신청 배지 + 처음 합석하게 된 밥친구가 있으면 단계 색 테두리(밥친구 장을 보면 꺼진다).
  Widget _profileFab() => ListenableBuilder(
    listenable: Listenable.merge([
      FriendsHub.instance.state,
      FriendsHub.instance.warmth,
    ]),
    builder: (ctx, child) {
      final n = FriendsHub.instance.state.value.incoming.length;
      final tier = FriendsHub.instance.warmth.value;
      return Stack(
        clipBehavior: Clip.none,
        children: [
          if (tier > 0)
            Semantics(
              label: t('fr_meal_fab'),
              child: WarmAvatar(
                size: 55,
                tier: tier,
                big: true,
                radius: BorderRadius.circular(NurungjiRadius.fabProfile),
                child: child!,
              ),
            )
          else
            child!,
          if (n > 0)
            Positioned(
              top: -4,
              right: -4,
              child: Semantics(
                label: tf('fr_badge_aria', {'n': '$n'}),
                child: Container(
                  constraints: const BoxConstraints(minWidth: 20),
                  height: 20,
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: NurungjiColors.urgentInk,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x4D5D4037),
                        blurRadius: 6,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    n > 9 ? '9+' : '$n',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    },
    // 웹 .fab-profile 처럼 다른 FAB보다 한 치수 크게(55/24).
    child: _fab(
      '',
      t('fab_profile'),
      _openProfile,
      size: 55,
      radius: NurungjiRadius.fabProfile,
      // 🍚 버튼 그림 = 로고(웹 .fab-logo 와 같은 46)
      icon: Image.asset(
        'assets/logo-512.png',
        width: 46,
        height: 46,
        cacheWidth: (46 * MediaQuery.devicePixelRatioOf(context)).round(),
      ),
    ),
  );

  Widget _fab(
    String emoji,
    String label,
    VoidCallback onTap, {
    Color? bg,
    double size = 50,
    double radius = NurungjiRadius.fab,
    double emojiSize = 20,
    bool glow = false, // 등록 버튼만: 옐로 그림자(웹 .fab-register)
    Widget? icon,
  }) {
    return Semantics(
      button: true,
      label: label, // 이모지 전용 FAB → 스크린리더용 라벨
      child: BounceTap(
        onTap: onTap,
        child: GlassSurface(
          // 원이 아니라 웹 .fab-btn 과 같은 둥근 사각형(50/20).
          radius: BorderRadius.circular(radius),
          color: bg ?? const Color(0xD9FFFFFF),
          shadowOverride: glow
              ? const BoxShadow(
                  color: Color(0x66FAC710),
                  blurRadius: 20,
                  offset: Offset(0, 6),
                )
              : null,
          // 유리 테두리 1px 이 양쪽에 붙으니 안쪽을 그만큼 줄여 바깥이 딱 [size] 가 되게
          child: SizedBox(
            width: size - 2,
            height: size - 2,
            child: Center(
              child: icon ?? Text(emoji, style: TextStyle(fontSize: emojiSize)),
            ),
          ),
        ),
      ),
    );
  }

  // ── 위쪽 한 줄(웹 #topBar) ──
  TopPanel? _topPanel; // 펴진 창
  bool _filterOpen = false; // 검색 창 안의 조건 칸
  String _filterBefore = ''; // 검색 창을 열 때의 조건(바뀌었으면 닫을 때 센다)
  bool _stripOn = true; // 자리 띠 — 갈 곳이 있으면 처음부터 켜져 있다

  Widget _topBar(List<ThisWeekItem> roomItems) => Positioned.fill(
    key: const ValueKey('map_top_bar'), // 그리는 순서가 바뀌어도 움직임이 이어지게
    child: MapTopBar(
      open: _topPanel,
      onOpen: _setTopPanel,
      stripOn: _stripOn,
      onStrip: (v) => setState(() => _stripOn = v),
      places: thisWeekPlaceCount(roomItems),
      strip: RoomStrip(items: roomItems, onTap: _openRoom),
      tabs: MapTabPill(tab: _tab, onTab: _onTab),
      searchDot:
          _search.text.trim().isNotEmpty ||
          (_tab == 'pickup' ? _pkEnglishOnly : !_filter.isEmpty),
      loading: _loading,
      panelBottom: _tab == 'pickup' ? 30 : 165,
      panelBuilder: (_, p) => switch (p) {
        TopPanel.help => const Padding(
          padding: EdgeInsets.only(top: 18),
          child: SupportSheet(),
        ),
        TopPanel.guide => GuidePanel(onGuide: _openGuide, onInsta: _openInsta),
        TopPanel.room => RoomSheet(
          items: roomItems,
          onOpen: _openRoomItem,
          onContact: _contactRoomItem,
          // 웹·아이폰은 앱을 닫은 동안 위치를 볼 수 없다
          footer: NearAlertService.supported
              ? NearAlertRow(
                  onOpen: _openNearAlert,
                  onSync: () => NearAlertService().sync(_clubs, _spots),
                )
              : null,
        ),
        TopPanel.search => _searchPanel(),
      },
    ),
  );

  void _setTopPanel(TopPanel? p) {
    if (_topPanel == p) return;
    FocusManager.instance.primaryFocus?.unfocus();
    if (_topPanel == TopPanel.search && _chipKey() != _filterBefore) {
      _trackFilter();
    }
    if (p == TopPanel.search) _filterBefore = _chipKey();
    setState(() {
      _topPanel = p;
      // 걸린 조건이 있으면 처음부터 펼쳐 보인다
      _filterOpen = p == TopPanel.search && _filter.chipCount > 0;
    });
    if (p != null) Track.event('top_panel_open', {'panel': p.name});
  }

  // 검색 창: 입력 + (동호회) 필터 / (픽업) English OK + 언어.
  Widget _searchPanel() {
    final isClubs = _tab == 'clubs';
    OutlineInputBorder border(Color c) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(NurungjiRadius.input),
      borderSide: BorderSide(color: c, width: 2),
    );
    final style = FilledButton.styleFrom(
      backgroundColor: NurungjiColors.chipBg,
      foregroundColor: NurungjiColors.dark,
      minimumSize: const Size(52, 44),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NurungjiRadius.button),
      ),
      textStyle: const TextStyle(
        fontFamily: 'Pretendard',
        fontSize: 14,
        fontWeight: FontWeight.w700,
      ),
    );
    final head = Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _search,
            autofocus: !_filterOpen,
            onChanged: _onSearch,
            textInputAction: TextInputAction.search,
            // 검색은 치는 대로 반영된다 — 키보드의 검색 버튼은 창을 닫고 지도를 보여 준다
            onSubmitted: (_) => _setTopPanel(null),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: Colors.white,
              contentPadding: const EdgeInsets.all(14),
              enabledBorder: border(const Color(0xFFEADFCE)),
              focusedBorder: border(NurungjiColors.yellow),
              hintText: t(isClubs ? 'search_ph' : 'pk_search_ph'),
            ),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w500,
              color: NurungjiColors.dark,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: isClubs
                    ? FilledButton(
                        onPressed: () {
                          // 자판이 조건 칸을 가리지 않게
                          FocusManager.instance.primaryFocus?.unfocus();
                          setState(() => _filterOpen = !_filterOpen);
                        },
                        style: style,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Flexible(child: Text(t('tb_filter'), maxLines: 1)),
                            if (!_filter.copyWith(keyword: '').isEmpty) ...[
                              const SizedBox(width: 8),
                              const CircleAvatar(
                                radius: 4,
                                backgroundColor: NurungjiColors.urgent,
                              ),
                            ],
                            const SizedBox(width: 4),
                            AnimatedRotation(
                              turns: _filterOpen ? 0.5 : 0,
                              duration: const Duration(milliseconds: 250),
                              child: const Icon(Icons.expand_more, size: 20),
                            ),
                          ],
                        ),
                      )
                    : Semantics(
                        selected: _pkEnglishOnly,
                        child: FilledButton(
                          onPressed: _toggleEnglishOnly,
                          style: style.copyWith(
                            backgroundColor: WidgetStatePropertyAll(
                              _pkEnglishOnly
                                  ? NurungjiColors.yellow
                                  : NurungjiColors.chipBg,
                            ),
                          ),
                          child: Text('🌐 ${t('english_only')}', maxLines: 1),
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: toggleLang,
                style: style,
                child: Text(isKo ? 'EN' : '한'),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              key: const ValueKey('open_places'),
              onPressed: _openPlaces,
              style: style,
              child: Text(t('pl_open'), maxLines: 1),
            ),
          ),
        ],
      ),
    );
    // 조건 칸은 같은 창 안에서 펼친다 — 물방울이 내용만큼 커진다
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        head,
        if (isClubs && _filterOpen)
          Flexible(
            child: FilterFields(
              filter: _filter,
              count: _clubs.where(_filter.matches).length,
              onChanged: _onFilter,
              onShow: () => _setTopPanel(null),
            ),
          ),
      ],
    );
  }

  // ── 내 장소에서 찾기 ──
  Future<void> _openPlaces() async {
    _setTopPanel(null);
    final data = await MyPlaces.load();
    final cam = (await _controller?.getCameraPosition())?.target;
    if (!mounted) return;
    _placesOpen = true;
    final hit = await Navigator.push<PlaceHit>(
      context,
      MaterialPageRoute(
        builder: (_) => PlacesMapScreen(
          data: data,
          clubs: _clubs,
          spots: _spots,
          center: (
            lat: cam?.latitude ?? 37.5559,
            lng: cam?.longitude ?? 127.0838,
          ),
        ),
      ),
    );
    _placesOpen = false;
    if (hit != null && mounted) await _showHit(hit);
  }

  // 도시락 식단표의 추천에서 고른 곳
  void _onOpenHit() {
    final hit = openHitRequest.value;
    if (hit == null || !mounted) return;
    openHitRequest.value = null;
    _showHit(hit);
  }

  Future<void> _showHit(PlaceHit hit) async {
    if (hit.club case final c?) {
      _onTab('clubs');
      await _focusAndShowClub(c);
    } else {
      _onTab('pickup');
      await _focusAndShowSpot(hit.spot!);
    }
  }

  Future<void> _openGuide(Guide g) async {
    Track.event('guide_open', {'no': g.no});
    await launchUrl(
      Uri.parse('https://www.instagram.com/reel/${g.reel}/'),
      mode: LaunchMode.externalApplication,
    );
  }

  Future<void> _openInsta() async {
    Track.event('insta_click', {'from': 'guide'});
    await launchUrl(
      Uri.parse('https://www.instagram.com/null_oongzi_do/'),
      mode: LaunchMode.externalApplication,
    );
  }

  // ── 🍚 여기 자리 있어요? ──
  // 항목은 데이터가 바뀌거나 분이 바뀔 때만 다시 만든다(검색 글자마다 build 가 돈다).
  List<ThisWeekItem> _roomCache = const [];
  List<Club>? _roomClubs;
  List<PickupSpot>? _roomSpots;
  int _roomMinute = -1;

  List<ThisWeekItem> get _roomItems {
    final now = DateTime.now();
    final minute = now.millisecondsSinceEpoch ~/ 60000;
    if (!identical(_roomClubs, _clubs) ||
        !identical(_roomSpots, _spots) ||
        _roomMinute != minute) {
      _roomClubs = _clubs;
      _roomSpots = _spots;
      _roomMinute = minute;
      _roomCache = buildThisWeek(clubs: _clubs, spots: _spots, now: now);
    }
    return _roomCache;
  }

  // 1분마다: 항목이 실제로 바뀌었을 때만 다시 그린다(같으면 아무것도 안 한다).
  void _refreshRoom() {
    if (!mounted) return;
    final before = _roomCache;
    final after = _roomItems;
    if (!sameThisWeekItems(before, after)) setState(() {});
  }

  void _openRoom() => _setTopPanel(TopPanel.room);

  // 줄 → 그 팀·크루 상세. 크루 상세는 픽업 목록 시트 안의 모드라 탭을 먼저 옮긴다.
  Future<void> _openRoomItem(ThisWeekItem e) async {
    _setTopPanel(null);
    if (e.refType == 'club') {
      final c = _clubs.where((x) => x.id == e.refId).firstOrNull;
      if (c == null) return;
      _onTab('clubs');
      await _focusAndShowClub(c);
    } else {
      final s = _spots.where((x) => x.id == e.refId).firstOrNull;
      if (s == null) return;
      _onTab('pickup');
      await _focusAndShowSpot(s);
    }
  }

  // 연락하기 → 상세의 첫 연락 버튼과 같은 일(via:'this_week').
  void _contactRoomItem(ThisWeekItem e) {
    if (e.refType == 'club') {
      final c = _clubs.where((x) => x.id == e.refId).firstOrNull;
      if (c != null) openClubPrimaryContact(c, via: kViaThisWeek);
    } else {
      final s = _spots.where((x) => x.id == e.refId).firstOrNull;
      if (s != null) openSpotPrimaryContact(s, via: kViaThisWeek);
    }
  }

  // 글자를 칠 때마다 다시 그려지므로 스낵바 대신 떠 있는 안내(웹과 같은 방식)
  bool get _noFilterResult =>
      _tab == 'clubs' &&
      !_loading &&
      _error == null &&
      !_filter.isEmpty &&
      !_clubs.any(_filter.matches);

  Widget _emptyResult() {
    return Semantics(
      liveRegion: true,
      child: GlassSurface(
        radius: BorderRadius.circular(999),
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const EmptyMark(size: 22, opacity: 0.6),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                t('empty_result'),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: NurungjiColors.dark,
                ),
              ),
            ),
            const SizedBox(width: 10),
            BounceTap(
              onTap: _clearFilter,
              child: Container(
                constraints: const BoxConstraints(minHeight: 36),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                decoration: BoxDecoration(
                  color: NurungjiColors.yellow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  t('empty_result_reset'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: NurungjiColors.dark,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _clearFilter() async {
    setState(() {
      _filter = const ClubFilter();
      _search.text = '';
    });
    await _refreshMarkers();
  }

  // 픽업 목록 시트 머리(웹 .pl-header): 제목 + 공유 / 지역 · 레벨 · English OK.
  Widget _pickupHeader() => Padding(
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t('pk_list_title'),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: NurungjiColors.dark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            // 현재 필터 목록을 링크 하나로 — 외국인 DM 대응의 핵심 동선.
            BounceTap(
              onTap: _sharePickupList,
              child: _headerPill(t('pk_list_share')),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // 좁은 화면·큰 글씨에서는 옆으로 흘린다(줄이 늘면 목록이 줄어든다)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _regionMenu(),
              const SizedBox(width: 8),
              _levelMenu(),
              const SizedBox(width: 8),
              Semantics(
                button: true,
                selected: _pkEnglishOnly,
                child: BounceTap(
                  onTap: _toggleEnglishOnly,
                  child: _headerPill(
                    t('english_ok'),
                    bg: _pkEnglishOnly ? _englishBlue : Colors.white,
                    fg: _pkEnglishOnly ? Colors.white : _englishBlue,
                    border: _pkEnglishOnly
                        ? _englishBlue
                        : const Color(0xFFCDD8F0),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  static const _englishBlue = Color(0xFF2B50AA);

  void _toggleEnglishOnly() {
    setState(() => _pkEnglishOnly = !_pkEnglishOnly);
    _refreshMarkers();
    _trackPickupFilter();
  }

  Widget _headerPill(
    String label, {
    Color bg = Colors.white,
    Color fg = NurungjiColors.brown,
    Color border = const Color(0xFFE6DDD2),
    bool menu = false, // 고르는 칸이면 ▾
  }) => Container(
    padding: EdgeInsets.fromLTRB(10, 6, menu ? 4 : 10, 6),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(11),
      border: Border.all(color: border),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 12,
            height: 1.35,
            fontWeight: FontWeight.w700,
            color: fg,
          ),
        ),
        if (menu) Icon(Icons.arrow_drop_down, size: 16, color: fg),
      ],
    ),
  );

  // 지역 선택 — 칩 8개를 상단 바에 다 못 넣어 팝업 메뉴로.
  Widget _regionMenu() {
    return PopupMenuButton<String>(
      tooltip: t('filter_region'),
      onSelected: (v) {
        setState(() => _pkRegion = v);
        _refreshMarkers();
        _trackPickupFilter();
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: '', child: Text(t('pk_region_all'))),
        ...regionOptionsAll.map(
          (r) => PopupMenuItem(value: r, child: Text(i18nRegion(r))),
        ),
      ],
      child: _headerPill(
        _pkRegion.isEmpty ? t('pk_region_all') : i18nRegion(_pkRegion),
        menu: true,
      ),
    );
  }

  // 목록에서 인스타 핸들 탭 → 상세를 거치지 않고 바로 인스타로.
  Future<void> _openSpotInsta(PickupSpot s) async {
    final handle = s.insta;
    if (handle == null || handle.isEmpty) return;
    Track.event('pickup_contact', {
      'id': s.id,
      'type': 'insta',
      'sport': s.sport,
      'has_reel': s.instaReels.isNotEmpty ? 1 : 0,
    });
    // NSM 전용 이벤트 — 웹 pickup-ui.js와 동일 스키마(+ via·flag). 목록 줄의 인스타는
    // 상세 연락과 같은 '기존 연락 길'로 보아 via:'detail'(계약: 기존 호출은 모두 detail).
    Track.event(
      'contact_click',
      spotContactParams(s.id, channel: 'instagram', via: kViaDetail),
    );
    final u = Uri.parse('https://instagram.com/$handle');
    if (await canLaunchUrl(u)) {
      await launchUrl(u, mode: LaunchMode.externalApplication);
    }
  }

  // 레벨 선택 — 외국인에게 "나 초보인데 가도 되나"가 핵심 질문이라 지역 다음으로 중요.
  Widget _levelMenu() {
    String label(String l) => l.isEmpty ? t('pk_level_all') : t('lv_$l');
    return PopupMenuButton<String>(
      tooltip: t('filter_level'),
      onSelected: (v) {
        setState(() => _pkLevel = v);
        _refreshMarkers();
        _trackPickupFilter();
      },
      itemBuilder: (_) => [
        PopupMenuItem(value: '', child: Text(t('pk_level_all'))),
        // 필터에도 설명을 붙인다 — 목록을 보는 사람(특히 외국인)이 기준을 알아야 고른다.
        ...pickupLevelOptions.map(
          (l) => PopupMenuItem(
            value: l,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(t('lv_$l')),
                Text(
                  pickupLevelDesc(l),
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: NurungjiColors.brown,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
      child: _headerPill(label(_pkLevel), menu: true),
    );
  }

  // 사용자가 픽업 필터를 바꿀 때마다. 웹 pickup-ui.js 와 같은 스키마.
  void _trackPickupFilter() {
    Track.event('filter_apply', {
      'scope': 'pickup',
      'region': _pkRegion,
      'level': _pkLevel,
      'english': _pkEnglishOnly ? 1 : 0,
    });
  }

  Future<void> _sharePickupList() async {
    final url = ShareService.pickupListUrl(
      region: _pkRegion,
      level: _pkLevel,
      englishOnly: _pkEnglishOnly,
    );
    Track.event('share', {
      'type': 'pickup_list',
      'region': _pkRegion,
      'level': _pkLevel,
      'english': _pkEnglishOnly,
    });
    await ShareService.osShare(ShareService.withUtm(url, 'os_sheet'));
  }

  Widget _errorBox() => Material(
    color: Colors.red.shade50,
    borderRadius: BorderRadius.circular(12),
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Text(
        t('data_load_err'),
        style: TextStyle(color: Colors.red.shade900, fontSize: 12),
      ),
    ),
  );
}

// 마커 롱프레스 릴스 미리보기 데이터(제목·릴스 URL·팀 상태 표시).
class _ReelPeek {
  final String title;
  final String reel;
  final String? cover; // 정지 커버(없으면 제네릭 카드)
  final String id; // reel_play 계측용
  final String marks; // 🔥🍚🥄 — 지도 라벨과 같은 표시
  const _ReelPeek({
    required this.title,
    required this.reel,
    required this.cover,
    required this.id,
    this.marks = '',
  });
}

// 배경 블러 + 릴스 커버 크게 — 인스타 피드 '꾹 누르면 릴스' 느낌. 바깥 탭/✕ → 닫힘.
// 진입 시 스크림(블러+딤)만 애니메이션.
class _ReelPeekOverlay extends StatefulWidget {
  final _ReelPeek data;
  final VoidCallback onClose;
  const _ReelPeekOverlay({required this.data, required this.onClose});

  @override
  State<_ReelPeekOverlay> createState() => _ReelPeekOverlayState();
}

class _ReelPeekOverlayState extends State<_ReelPeekOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ac = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  )..forward();

  @override
  void dispose() {
    _ac.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ac,
      // 카드는 1회만 빌드(웹뷰 재생성 방지) — 스크림만 프레임마다 갱신.
      child: Center(child: _card(context, widget.data)),
      builder: (_, child) {
        final v = Curves.easeOut.transform(_ac.value);
        return Stack(
          children: [
            // 블러 + 어둡게 스크림 — 탭하면 닫힘. (네이티브 맵은 플랫폼뷰라
            // 일부 기기에서 blur 미반영 가능 → 딤으로 항상 초점 보장)
            Positioned.fill(
              child: GestureDetector(
                onTap: widget.onClose,
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 18 * v, sigmaY: 18 * v),
                  // 웹 릴스 피크와 같은 갈색 딤 rgba(93,64,55,.45).
                  child: Container(color: Color.fromRGBO(93, 64, 55, 0.45 * v)),
                ),
              ),
            ),
            child!,
          ],
        );
      },
    );
  }

  Widget _card(BuildContext context, _ReelPeek d) {
    final maxH = MediaQuery.of(context).size.height * 0.76;
    return GestureDetector(
      onTap: () {}, // 카드 내부 탭은 닫힘으로 전파하지 않음
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 22),
        constraints: BoxConstraints(maxHeight: maxH, maxWidth: 460),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [
            BoxShadow(
              color: Color(0x555D4037),
              blurRadius: 30,
              offset: Offset(0, 12),
            ),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 헤더: 이름(+🔥🍚🥄 상태 표시) · 닫기
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 6, 2),
              child: Row(
                children: [
                  if (d.marks.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: Text(
                        d.marks,
                        style: const TextStyle(fontSize: 16),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      d.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                        color: NurungjiColors.dark,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: widget.onClose,
                    icon: const Icon(Icons.close, size: 20),
                    color: NurungjiColors.brown,
                  ),
                ],
              ),
            ),
            // 릴스 커버 카드(탭하면 인스타)
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 2),
                child: ReelCard(
                  url: d.reel,
                  cover: d.cover,
                  source: 'peek',
                  id: d.id,
                ),
              ),
            ),
            // 닫기/재생 힌트
            Padding(
              padding: const EdgeInsets.only(top: 2, bottom: 10),
              child: Text(
                t('reel_peek_hint'),
                style: const TextStyle(
                  fontSize: 12,
                  color: NurungjiColors.brown,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
