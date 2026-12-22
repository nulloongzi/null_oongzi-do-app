// club_form_screen.dart — 동호회(클럽) 등록/수정 폼. 웹 registration.js 포팅.
// 폼은 로그인 없이 열고, 제출할 때 로그인한다(웹 submitRegistration 로그인 게이트와 같음).
// 로그인하면 쓴 내용 그대로 이어서 저장한다. 좌표는 지도 피커로 직접 선택(지오코딩 불필요).
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import '../models/club.dart';
import '../models/schedule_block.dart';
import '../services/target_parse.dart';
import '../services/club_admin.dart';
import '../services/data_repository.dart';
import '../services/deep_link_service.dart' show kCaptureMode;
import '../services/analytics.dart';
import '../services/geocoding_service.dart';
import '../services/i18n.dart';
import '../services/sanitize.dart';
import '../widgets/field_error_text.dart';
import '../theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/chip_select.dart';
import '../widgets/map_picker.dart';
import '../widgets/reel_editor.dart';
import '../widgets/schedule_editor.dart';
import 'login_screen.dart';

/// 캡처 시연용: 등록 폼을 밖에서 한 단계씩 진행시킨다.
///
/// 폼 상태는 private 이고 시연은 손으로 입력할 수 없다. 값만 밀어 넣는 게 아니라
/// 사용자가 하는 것과 **같은 코드 경로**(_geocode·_pickLocation·_submit)를 부른다 —
/// 그래야 영상에 나오는 게 실제 동작과 같다.
/// 값은 "<단계>:<일련번호>" 로 준다. 같은 단계를 연달아 부를 수 있어야 해서다.
final ValueNotifier<String> clubFormDemo = ValueNotifier<String>('');

/// 방금 끝난 단계를 시연 쪽에 알린다("<단계>:<일련번호>").
///
/// 지오코딩·저장은 네트워크라 고정 대기로는 못 맞춘다. 실측에서 첫 지오코딩이
/// 5초 걸렸는데 3초만 기다렸더니, 늦게 도착한 결과가 그 사이에 입력한 시설
/// 이름을 덮어써서 ② 단계가 통째로 사라졌다. 기다릴 것은 시간이 아니라 완료다.
final ValueNotifier<String> clubFormDemoDone = ValueNotifier<String>('');

/// 동호회 등록/수정 폼: 풀스크린 라우트 대신 지도 위 모달 바텀시트(웹 등록 팝업 대응).
/// 등록·수정 성공 시 true 반환.
Future<bool?> showClubFormSheet(
  BuildContext context, {
  required NLatLng initialCenter,
  Club? editing,
}) => showAppSheet<bool>(
  context,
  background: Colors.white, // 웹 등록 모달: 흰 배경
  child: ClubFormScreen(initialCenter: initialCenter, editing: editing),
);

class ClubFormScreen extends StatefulWidget {
  final NLatLng initialCenter;
  final Club? editing; // 수정 모드면 기존 클럽
  const ClubFormScreen({
    super.key,
    this.initialCenter = const NLatLng(37.5559, 127.0838),
    this.editing,
  });

  @override
  State<ClubFormScreen> createState() => _ClubFormScreenState();
}

class _ClubFormScreenState extends State<ClubFormScreen> {
  final _repo = DataRepository();

  final _name = TextEditingController();
  final _targetNote = TextEditingController();
  final _address = TextEditingController();
  final _price = TextEditingController();
  final _insta = TextEditingController();
  final _link = TextEditingController();
  final _ownerEmail =
      TextEditingController(); // 관리자 전용: 소유자 재지정(웹 regOwnerEmail)
  bool _isAdminUser = false;
  bool _areaOnly = false; // 대략적인 위치만 공개(location_precision: area)
  String? _ownerHint; // 관리자 힌트: 현재 소유자 닉네임(웹 reg_owner_hint)
  final List<TextEditingController> _reels = []; // 릴스 다중 입력(행마다 1개)

  final Set<String> _targets = {};
  final List<ScheduleBlock> _blocks = [];

  double? _lat;
  double? _lng;
  // 좌표를 주소 검색으로 얻었는가(지도에서 직접 찍지 않음). 그렇다면 저장 전에
  // 지도로 '여기가 맞나요?' 를 확인받는다(웹 needsConfirm). 같은 이름의 학교가 여럿이거나
  // 장소 검색이 다른 동네를 집어도, 조용히 저장하면 아무도 모른다.
  GeoResult? _unconfirmedGeo;
  bool _saving = false;
  bool _geocoding = false;

  // 인라인 에러(웹 regError 대응): 폼 상단 배너 + 미입력 필수 필드 하이라이트.
  String? _formError;
  // 칸별 입력 오류 — 칸 바로 아래에 이유를 적는다(웹 js/field-error.js 와 같은 규칙)
  final Map<String, String> _fieldErr = {};
  // 선택 정보(접힘) 안의 칸에 오류가 나면 펼친다
  bool _optionalErr = false;

  // 캡처 시연: '선택 정보' 접힘 섹션을 코드로 펼치기 위한 상태/앵커.
  // ExpansionTileController 는 현재 stable 에서 deprecated 라 --fatal-infos 게이트에
  // 걸린다. 대신 key 를 바꿔 initiallyExpanded 로 다시 만든다(시연 전용 경로).
  bool _demoOptionalOpen = false;
  final GlobalKey _optionalKey = GlobalKey();
  final GlobalKey _schedKey = GlobalKey();
  final GlobalKey _reelKey = GlobalKey();
  final GlobalKey _areaKey = GlobalKey(); // 대략적인 위치만 공개(시연이 스크롤해 체크한다)

  // 운영자가 릴스를 숨긴 팀(reels_hidden). 모델이 릴스를 비워 두므로 칸을 열어 두면
  // 저장 한 번에 숨긴 원본이 지워진다 — 잠그고, 저장 때 릴스 필드를 보내지 않는다.
  bool get _reelsLocked => widget.editing?.reelsHidden == true;
  final GlobalKey _submitKey = GlobalKey();

  bool get _isEdit => widget.editing != null;

  // 칸 하나에 묶이지 않는 흐름 안내(위치 고르기·동네 범위 실패)는 폼 상단 배너로(웹 showRegError 대응).
  void _err(String msg) {
    if (!mounted) return;
    setState(() => _formError = msg);
  }

  // 칸의 입력 실수는 그 칸 아래에(웹 window.fieldError 대응). optional: 접힌 '선택 정보' 안의 칸
  void _fieldError(String key, String msg, {bool optional = false}) {
    if (!mounted) return;
    setState(() {
      _fieldErr[key] = msg;
      if (optional) _optionalErr = true;
    });
  }

  // 주소 → 좌표 (Cloud Function). 실패 시 지도 피커로 폴백 안내.
  Future<void> _geocode() async {
    final addr = _address.text.trim();
    if (addr.isEmpty) {
      _snack(t('f_addr_empty'));
      return;
    }
    setState(() => _geocoding = true);
    final r = await GeocodingService.geocode(addr);
    if (!mounted) return;
    setState(() {
      _geocoding = false;
      if (r != null) {
        // 주소로 찾은 경우엔 입력값을 보존한다 — 사용자가 적은 주소가 더 정확할
        // 수 있고, 정규화된 표기로 덮어쓰면 되레 낯설어진다(웹과 같은 방향).
        //
        // 다만 **장소 이름으로** 찾았다면 얘기가 다르다. '석관중' 은 주소가 아니라
        // 이름이라, 그대로 두면 다른 사람에게 주소로 안 읽힌다. 이때만 실제
        // 도로명으로 채운다(이후 직접 수정 가능).
        _lat = r.lat;
        _lng = r.lng;
        _unconfirmedGeo = r;
        if (r.matchedByPlaceName && (r.roadAddress ?? '').isNotEmpty) {
          _address.text = r.roadAddress!;
        }
      }
    });
    if (r != null) {
      _snack(
        r.matchedByPlaceName && r.placeName != null
            ? '${r.placeName} ${t('f_addr_found')}'
            : t('f_addr_found'),
      );
    } else {
      // 지오코딩 실패 → 하드 블록 대신 지도 피커로 폴백 유도(웹과 동일 방향).
      Track.event('registration_geocode_fail');
      _snack(t('f_addr_notfound'));
      await _pickLocation();
    }
  }

  // 웹 reg-target-chip data-val: 값은 한글 고정(필터·기존데이터 호환), 라벨만 한/영.
  List<ChipOption> get _targetOptions => [
    (label: t('t_adult'), value: '성인'),
    (label: t('t_college'), value: '대학생'),
    (label: t('t_youth'), value: '청소년'),
    (label: t('t_any'), value: '무관'),
    (label: t('t_women'), value: '여성전용'),
    (label: t('t_men'), value: '남성전용'),
    (label: t('t_expro'), value: '선출가능'),
    (label: t('t_6s'), value: '6인제'),
  ];

  @override
  void initState() {
    super.initState();
    final e = widget.editing;
    if (e != null) {
      _name.text = e.name;
      _address.text = e.address ?? '';
      _price.text = e.price ?? '';
      _insta.text = e.insta ?? '';
      for (final r in e.instaReels) {
        _reels.add(TextEditingController(text: r)); // 멀티 릴스: 행마다 하나
      }
      _link.text = e.link ?? '';
      _lat = e.lat;
      _lng = e.lng;
      _areaOnly = isAreaOnly(e);
      // target 문자열 → 칩 + 기타 메모. 메모까지 되돌려야 한다 — 안 그러면
      // 수정하고 저장하는 것만으로 괄호 안 내용이 소리 없이 지워진다.
      final parts = parseTargetValue(e.target, [
        for (final o in _targetOptions) o.value,
      ]);
      _targets.addAll(parts.chips);
      _targetNote.text = parts.note;

      // schedule_raw 가 없는 문서(구글시트 접수분)는 텍스트에서 되살린다.
      // 없으면 상세엔 시간표가 보이는데 폼만 비어서, 사용자가 멀쩡한 시간을
      // 처음부터 다시 입력해야 했다.
      _blocks.addAll(ScheduleBlock.groupFromRaw(e.scheduleRaw));
      if (_blocks.isEmpty) {
        _blocks.addAll(ScheduleBlock.groupFromText(e.schedule));
      }
    }
    if (_blocks.isEmpty) _blocks.add(ScheduleBlock());
    if (_reels.isEmpty) _reels.add(TextEditingController()); // 최소 1행 노출
    _repo
        .isAdmin()
        .then((v) {
          if (mounted && v) {
            setState(() => _isAdminUser = true);
            if (_isEdit) _loadOwnerHint(); // 소유자 이메일 필드 힌트(관리자 전용)
          }
        })
        .catchError((_) {});
    // 측정 파리티(웹 registration_open): 등록 폼 도달 = 퍼널 진입 신호
    Track.event('registration_open', {'mode': _isEdit ? 'edit' : 'create'});
    if (kCaptureMode) clubFormDemo.addListener(_onDemo);
  }

  // ── 캡처 시연 ────────────────────────────────────────────────
  void _onDemo() {
    final v = clubFormDemo.value;
    if (v.isEmpty) return;
    unawaited(_demoStep(v.split(':').first));
  }

  /// 한 글자씩 넣어 '사람이 치는' 것처럼 보이게 한다. 값을 한 번에 꽂으면
  /// 영상에서 글자가 순간이동해 합성한 티가 난다.
  Future<void> _demoType(TextEditingController c, String text) async {
    c.text = '';
    for (var i = 0; i < text.length; i++) {
      if (!mounted) return;
      c.text = text.substring(0, i + 1);
      c.selection = TextSelection.collapsed(offset: c.text.length);
      await Future<void>.delayed(const Duration(milliseconds: 55));
    }
  }

  /// 시연 중 앵커 위젯이 화면에 들어오도록 스크롤한다. SingleChildScrollView 에
  /// 컨트롤러가 없어도 가장 가까운 Scrollable 을 찾아 준다.
  Future<void> _demoScrollTo(GlobalKey k, double alignment) async {
    final ctx = k.currentContext;
    if (ctx == null) return;
    await Scrollable.ensureVisible(
      ctx,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOut,
      alignment: alignment,
    );
  }

  Future<void> _demoStep(String step) async {
    if (!mounted) return;
    switch (step) {
      case 'name':
        await _demoType(_name, '누룽지 배구클럽');
      case 'target':
        if (mounted) setState(() => _targets.add('성인'));
      case 'addr_type': // ① 직접 입력
        // 폼 힌트에 적힌 예시 주소 — 지오코딩이 확실히 잡는다. 앞서 쓰던
        // '서울 성북구 화랑로13길 144' 는 네이버가 0건을 돌려줘 장소 검색으로
        // 넘어갔고, 스낵바에 체육관 이름이 떠서 '주소를 그대로 입력' 자막과
        // 어긋났다(①과 ②의 구분이 무너진다).
        await _demoType(_address, '서울 송파구 올림픽로 424');
      case 'addr_place': // ② 시설 이름으로
        await _demoType(_address, '잠실학생체육관');
      case 'addr_search': // ①② 같은 버튼 — 서버가 주소 실패 시 장소 검색으로 넘어간다
        await _geocode();
      case 'addr_map': // ② 지도에서 고르기(확정은 mapPickerDemoConfirm)
        await _pickLocation();
      case 'area_only': // 대략적인 위치만 공개 — 체크하면 아래에 설명이 펼쳐진다
        await _demoScrollTo(_areaKey, 0.35);
        if (mounted) setState(() => _areaOnly = true);
      case 'optional': // 선택 정보 펼치기
        if (!_demoOptionalOpen) {
          setState(() => _demoOptionalOpen = true);
          // 새 key 로 다시 만들어진 뒤에야 앵커가 레이아웃된다.
          await Future<void>.delayed(const Duration(milliseconds: 260));
          await _demoScrollTo(_optionalKey, 0.02);
        }
      case 'schedule': // 요일 칩을 하나씩 — 한 번에 꽂으면 합성한 티가 난다
        // 섹션 맨 위로 붙여 놓으면 요일 칩이 자막 띠(화면 위 14~27%) 뒤로
        // 숨는다 — 실측: '체크 두 번' 자막이 정작 체크되는 칩을 가렸다.
        await _demoScrollTo(_schedKey, 0.5);
        if (_blocks.isEmpty) _blocks.add(ScheduleBlock());
        final b = _blocks.first;
        for (final d in ['화', '목']) {
          if (!mounted) return;
          final picked = {...b.days, d};
          final next = ScheduleBlock.dayOrder.where(picked.contains).toList();
          setState(() => b.days = next);
          await Future<void>.delayed(const Duration(milliseconds: 420));
        }
      case 'reel': // 릴스 링크 한 줄 — 제출은 하지 않는다(시연 전용)
        await _demoScrollTo(_reelKey, 0.45);
        if (_reels.isEmpty) _reels.add(TextEditingController());
        await _demoType(
          _reels.first,
          'https://www.instagram.com/reel/DHx9kQ2yLmN/',
        );
      case 'price':
        // 스크롤하지 않는다. schedule 단계가 잡아 놓은 위치에서 회비 칸이
        // 이미 화면 안이고, 여기서 더 내리면 방금 켠 요일 칩이 자막 띠 뒤로
        // 도로 숨는다(실측: '체크 두 번' 자막의 마지막 1.7초).
        await _demoType(_price, '월 3만원 / 게스트 1만원');
      case 'submit':
        // 선택 정보를 펼친 뒤엔 등록 버튼이 화면 밖이다. 스크롤해 놓지 않으면
        // 영상에서 '누른 적 없는데 폼이 닫히는' 장면이 된다(탭 표시도 헛돈다).
        await _demoScrollTo(_submitKey, 1);
        // 탭 표시를 앞 비트에서 역산하면 스크롤에 걸린 시간만큼 어긋난다
        // (실측: 물결이 아직 화면 밖인 버튼 자리에 떴다). 누르는 순간을
        // 앱이 직접 찍어서 탭 표시가 그 비트에 그대로 붙게 한다.
        if (kCaptureMode) debugPrint('CAPTURE_BEAT reg_tap_submit');
        await Future<void>.delayed(const Duration(milliseconds: 150));
        if (!mounted) return;
        await _submit();
    }
    clubFormDemoDone.value = '$step:${DateTime.now().microsecondsSinceEpoch}';
  }

  @override
  void dispose() {
    clubFormDemo.removeListener(_onDemo);
    for (final c in [
      _name,
      _targetNote,
      _address,
      _price,
      _insta,
      _link,
      _ownerEmail,
    ]) {
      c.dispose();
    }
    for (final c in _reels) {
      c.dispose();
    }
    super.dispose();
  }

  // 현재 소유자(registered_by)의 공개 users 문서에서 닉네임 조회 → 이메일 필드
  // 힌트로 표시(웹 registration.js:212-229 placeholder 대응). 실패는 조용히 무시.
  Future<void> _loadOwnerHint() async {
    final uid = widget.editing?.registeredBy;
    if (uid == null || uid.isEmpty) {
      if (mounted) setState(() => _ownerHint = t('cf_owner_none'));
      return;
    }
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(uid)
          .get();
      final d = doc.data();
      if (!mounted || d == null) return;
      final nick = (d['full_nickname'] ?? d['nickname'] ?? uid).toString();
      setState(() {
        _ownerHint = t('cf_owner_current').replaceAll('{nick}', nick);
      });
    } catch (_) {}
  }

  void _snack(String msg) {
    if (!mounted) return;
    // '잠실학생체육관 위치를 찾았어요' 같은 안내는 시연 영상의 핵심 장면이다.
    // 기본 위치의 스낵바는 화면 맨 아래라 9:16 정규화에서 제스처바와 함께
    // 잘려나갈 수 있다 → 캡처 빌드에서만 살짝 띄운다(map_screen 과 같은 처리).
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: kCaptureMode
            ? SnackBarBehavior.floating
            : SnackBarBehavior.fixed,
        margin: kCaptureMode
            ? const EdgeInsets.only(left: 24, right: 24, bottom: 120)
            : null,
      ),
    );
  }

  // 웹 getRegTargetValue: 선택칩 ', ' 결합 + 메모를 괄호로 덧붙임
  String _targetValue() {
    final base = _targetOptions
        .where((o) => _targets.contains(o.value))
        .map((o) => o.value)
        .join(', ');
    final note = _targetNote.text.trim();
    if (note.isEmpty) return base;
    return base.isEmpty ? note : '$base ($note)';
  }

  Future<void> _pickLocation() async {
    final start = (_lat != null && _lng != null)
        ? NLatLng(_lat!, _lng!)
        : widget.initialCenter;
    final result = await Navigator.push<(double, double)>(
      context,
      MaterialPageRoute(builder: (_) => MapPickerScreen(initial: start)),
    );
    if (result != null) {
      setState(() {
        _lat = result.$1;
        _lng = result.$2;
        _unconfirmedGeo = null; // 지도에서 직접 찍었다 = 이미 확인함
      });
      // 웹 coord2Address 대응: 찍은 좌표의 주소를 자동으로 채운다(이후 수정 가능).
      // 프로그램적 대입은 onChanged를 안 타므로 방금 확정한 좌표가 무효화되지 않는다.
      final before = _address.text;
      final addr = await GeocodingService.reverseGeocode(result.$1, result.$2);
      if (mounted && _address.text == before) {
        if (addr != null) {
          _address.text = addr;
        } else if (before.trim().isEmpty) {
          // 실패 + 주소칸 비어있음 → 기본 문구(웹 registration.js:305-309)
          _address.text = t('f_map_loc');
        }
      }
    }
  }

  Future<void> _submit() async {
    // 재검증 전에 이전 에러 상태 초기화(웹 clearRegError 대응)
    setState(() {
      _formError = null;
      _fieldErr.clear();
    });
    final name = _name.text.trim();
    final target = _targetValue();
    final address = _address.text.trim();
    if (name.isEmpty || target.isEmpty || address.isEmpty) {
      setState(() {
        if (name.isEmpty) _fieldErr['name'] = t('cf_err_name');
        if (target.isEmpty) _fieldErr['target'] = t('cf_err_target');
        if (address.isEmpty) _fieldErr['address'] = t('cf_err_addr');
      });
      return;
    }
    // 길이 가드(웹과 동일 · permission-denied 예방)
    if (name.length > 60) return _fieldError('name', t('cf_name_max'));
    if (target.length > 80) return _fieldError('target', t('cf_target_max'));
    if (address.length > 200) {
      return _fieldError('address', t('cf_addr_max'));
    }

    final price = _price.text.trim();
    if (price.length > 100) {
      return _fieldError('price', t('cf_price_max'), optional: true);
    }

    // insta 핸들(선택)
    var insta = _insta.text.trim();
    if (insta.isNotEmpty) {
      final s = Sanitize.instaHandle(insta);
      if (s.isEmpty) {
        return _fieldError('insta', t('cf_insta_invalid'), optional: true);
      }
      insta = s;
    }
    // 가입/문의 링크(선택)
    var link = _link.text.trim();
    if (link.isNotEmpty) {
      final s = Sanitize.url(link);
      if (s.isEmpty) {
        return _fieldError('link', t('f_link_invalid'), optional: true);
      }
      link = s;
    }
    // 릴스(선택, 여러 개): 행 분해·permalink 검증·중복 제거는 collectReels가
    // 일괄 처리(웹 registration.js:358-368 멀티 릴스 루프 대응)
    // 운영자가 숨긴 팀은 릴스 칸이 잠겨 있고, 릴스 필드를 아예 보내지 않는다.
    final reels = _reelsLocked
        ? const <String>[]
        : Sanitize.collectReels(_reels.map((c) => c.text));
    if (reels == null) {
      return _fieldError('reels', t('f_reel_invalid'), optional: true);
    }
    if (reels.length > Sanitize.maxReels) {
      return _fieldError(
        'reels',
        tf('f_reel_too_many', {'max': '${Sanitize.maxReels}'}),
        optional: true,
      );
    }

    // 로그인 게이트(웹 submitRegistration 과 같음): 폼은 로그인 없이 쓰고, 제출할 때
    // 로그인한다. 처음 온 사람이 폼도 보기 전에 로그인 화면에서 나가지 않게 하려는 것.
    // 폼 시트는 로그인 화면 아래에 그대로 남아 있으니 쓴 내용은 사라지지 않고,
    // 로그인하면 이 제출을 그대로 이어 간다. 검사를 먼저 하는 건 로그인까지 하고
    // 나서야 빈칸 오류를 보는 일을 막기 위해서다.
    if (_repo.currentUid == null) {
      Track.event('registration_login_gate'); // 웹과 같은 이벤트 이름
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(
          builder: (_) => LoginScreen(hint: t('cf_login_hint')),
        ),
      );
      if (!mounted || _repo.currentUid == null) return; // 로그인 안 함 → 폼 유지
    }

    setState(() => _saving = true);
    // 좌표 미확정이면 제출 시 주소 지오코딩 폴백(웹 registration.js:407-432).
    // 성공해도 주소는 사용자 입력값 그대로 저장(roadAddress로 교체하지 않음).
    if (_lat == null || _lng == null) {
      final r = await GeocodingService.geocode(address);
      if (!mounted) return;
      if (r == null) {
        Track.event('registration_geocode_fail');
        setState(() => _saving = false);
        _err(t('f_pick_loc'));
        // 웹(:426-436)·앱의 주소검색 버튼과 동일: 에러만 두지 않고 피커를 연다.
        await _pickLocation();
        return;
      }
      setState(() {
        _lat = r.lat;
        _lng = r.lng;
        _unconfirmedGeo = r;
      });
    }

    // 찾은 위치를 보여 주고 확인받는다(웹 confirmLocationOnMap). 취소하면 폼으로
    // 돌아가고(입력 그대로), 지도를 옮겼으면 옮긴 좌표를 쓴다.
    final geo = _unconfirmedGeo;
    if (geo != null) {
      final matched = [
        if ((geo.placeName ?? '').isNotEmpty)
          tf('mp_matched_place', {'name': geo.placeName!}),
        if ((geo.roadAddress ?? '').isNotEmpty)
          tf('mp_matched_addr', {'addr': geo.roadAddress!}),
      ].join(' · ');
      final picked = await Navigator.push<(double, double)>(
        context,
        MaterialPageRoute(
          builder: (_) => MapPickerScreen(
            initial: NLatLng(_lat!, _lng!),
            confirm: true,
            matched: matched,
          ),
        ),
      );
      if (!mounted) return;
      if (picked == null) {
        setState(() => _saving = false);
        return;
      }
      setState(() {
        _lat = picked.$1;
        _lng = picked.$2;
        _unconfirmedGeo = null;
      });
    }

    // ── 위치 공개 수준 ──
    // '대략만'을 골랐으면 **여기서** 값을 뭉갠다. 화면에서만 흐리는 건 소용이
    // 없다 — clubs 는 allow read: if true 라 Firestore 를 직접 읽으면 정확한
    // 값이 그대로 나온다. 원본 주소는 기기 밖으로 나가지 않는다.
    var saveLat = _lat;
    var saveLng = _lng;
    var saveAddress = address;
    if (_areaOnly) {
      saveLat = roundToAreaGrid(_lat);
      saveLng = roundToAreaGrid(_lng);
      var label = areaLabel(address);
      if (label.isEmpty && saveLat != null && saveLng != null) {
        // '하남종합운동장국민체육센터' 처럼 주소가 아예 없는 입력. 뭉갠 좌표를
        // 거꾸로 물어 시·군·구를 얻는다.
        label = areaLabel(
          await GeocodingService.reverseGeocode(saveLat, saveLng),
        );
        if (!mounted) return;
      }
      if (label.isEmpty) {
        // 라벨이 없다고 원문을 그대로 두면 흐리려던 게 무의미해진다 — 멈춘다.
        setState(() => _saving = false);
        return _err(t('reg_area_label_fail'));
      }
      saveAddress = label;
    }

    final fields = <String, dynamic>{
      'name': name,
      'target': target,
      'address': saveAddress,
      'coordinates': {'lat': saveLat, 'lng': saveLng},
      'location_precision': _areaOnly ? 'area' : 'exact',
      'schedule': ScheduleBlock.toText(_blocks),
      'schedule_raw': ScheduleBlock.toRaw(_blocks),
      'price': price,
      'contact': {'insta': insta, 'link': link},
      if (!_reelsLocked) ...{
        'insta_reel': reels.isNotEmpty ? reels.first : '', // 웹 호환(단일)
        'insta_reels': reels,
      },
    };

    try {
      if (_isEdit) {
        // 관리자 전용: 소유자 재지정을 먼저 — 실패하면 저장 자체를 중단
        // (웹 registration.js:456-476 재지정→update 순서와 동일)
        final ownerEmail = _ownerEmail.text.trim().toLowerCase();
        if (_isAdminUser && ownerEmail.isNotEmpty) {
          await FirebaseFunctions.instance
              .httpsCallable('adminReassignOwner')
              .call({'clubId': widget.editing!.id, 'email': ownerEmail});
        }
        await _repo.updateClub(widget.editing!.id, fields);
      } else {
        await _repo.createClub(fields);
      }
      if (!mounted) return;
      Track.event('club_register', {'mode': _isEdit ? 'edit' : 'create'});
      _snack(_isEdit ? t('cf_updated') : t('cf_created'));
      Navigator.pop(context, true);
    } catch (e) {
      setState(() => _saving = false);
      // 원문 오류는 로그로, 사용자에겐 한 문장(웹 reg_error 와 같은 문구)
      debugPrint('club save: $e');
      _err(t('cf_save_err'));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(_isEdit ? t('cf_edit_title') : t('cf_title')),
            _tipBanner(),
            if (_formError != null) _errorBanner(_formError!),
            _group(
              t('cf_name'),
              _input(_name, t('cf_name_hint'), error: _fieldErr['name']),
            ),
            _group(
              t('cf_target'),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  MultiChoiceChips(
                    options: _targetOptions,
                    selected: _targets,
                    onChanged: (s) => setState(() {
                      _targets
                        ..clear()
                        ..addAll(s);
                      _fieldErr.remove('target');
                    }),
                  ),
                  const SizedBox(height: 8),
                  _input(_targetNote, t('cf_target_note')),
                ],
              ),
              error: _fieldErr['target'],
            ),
            _group(
              t('cf_addr'),
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _addressRow(error: _fieldErr['address']),
                  _areaOnlyRow(),
                ],
              ),
            ),
            // 선택 정보는 접기 섹션으로(체감 폼 길이 축소). 편집 시엔 펼쳐 시작.
            Theme(
              key: _optionalKey,
              data: Theme.of(
                context,
              ).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                // 시연이 펼칠 때 key 가 바뀌어 initiallyExpanded 가 다시 먹는다.
                key: ValueKey('cf_optional_${_demoOptionalOpen}_$_optionalErr'),
                initiallyExpanded: _isEdit || _demoOptionalOpen || _optionalErr,
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                title: Text(
                  t('cf_optional_summary'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    color: NurungjiColors.brown,
                    fontSize: 14,
                  ),
                ),
                children: [
                  const SizedBox(height: 8),
                  KeyedSubtree(
                    key: _schedKey,
                    child: _group(
                      t('cf_sched'),
                      ScheduleEditor(
                        blocks: _blocks,
                        onChanged: () => setState(() {}),
                      ),
                    ),
                  ),
                  _group(
                    t('cf_price'),
                    _input(
                      _price,
                      t('cf_price_hint'),
                      error: _fieldErr['price'],
                    ),
                  ),
                  _group(
                    t('cf_insta'),
                    _input(
                      _insta,
                      t('cf_insta_hint'),
                      error: _fieldErr['insta'],
                    ),
                  ),
                  KeyedSubtree(
                    key: _reelKey,
                    child: _group(
                      t('f_reel_label'),
                      _reelsLocked
                          ? const ReelsHiddenNotice()
                          : ReelEditor(
                              controllers: _reels,
                              onChanged: () =>
                                  setState(() => _fieldErr.remove('reels')),
                            ),
                      error: _fieldErr['reels'],
                    ),
                  ),
                  _group(
                    t('cf_link'),
                    _input(
                      _link,
                      t('f_contact_hint'),
                      error: _fieldErr['link'],
                    ),
                  ),
                ],
              ),
            ),
            if (_isAdminUser && _isEdit)
              _group(
                t('cf_owner_email'),
                // 힌트에 현재 소유자 닉네임(웹 reg_owner_hint placeholder 대응)
                _input(_ownerEmail, _ownerHint ?? t('cf_owner_email_hint')),
              ),
            const SizedBox(height: 8),
            ElevatedButton(
              key: _submitKey,
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: NurungjiColors.dark,
                      ),
                    )
                  : Text(_isEdit ? t('save') : t('cf_submit')),
            ),
          ],
        ),
      ),
    );
  }

  // 장소별 개별 등록 안내 배너(웹 index.html:291-293 노란 tip 배너 대응)
  Widget _tipBanner() {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0x1AFFC107), // rgba(255,193,7,.1)
        border: const Border(
          left: BorderSide(color: Color(0xFFFFC107), width: 3),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        t('cf_tip'),
        style: const TextStyle(
          color: Color(0xFF555555),
          fontSize: 13,
          height: 1.4,
        ),
      ),
    );
  }

  // 인라인 에러 배너(웹 .reg-error 대응)
  Widget _errorBanner(String msg) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEA),
        border: const Border(
          left: BorderSide(color: Color(0xFFD32F2F), width: 3),
        ),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        msg,
        style: const TextStyle(
          color: Color(0xFFB71C1C),
          fontSize: 13,
          height: 1.45,
        ),
      ),
    );
  }

  // error: 칸이 아닌 묶음(대상 칩·릴스)의 오류 — 묶음 아래에 같은 모양으로 적는다
  Widget _group(String label, Widget child, {String? error}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: error != null ? NurungjiColors.error : NurungjiColors.dark,
            ),
          ),
          const SizedBox(height: 8),
          child,
          if (error != null) FieldErrorText(error),
        ],
      ),
    );
  }

  Widget _input(TextEditingController c, String hint, {String? error}) {
    return TextField(
      controller: c,
      // 고치기 시작하면 표시를 지운다(웹 field-error.js 와 같음)
      onChanged: error == null ? null : (_) => setState(() => _clearErr(c)),
      decoration: InputDecoration(hintText: hint, errorText: error),
    );
  }

  void _clearErr(TextEditingController c) {
    final key = {
      _name: 'name',
      _price: 'price',
      _insta: 'insta',
      _link: 'link',
    }[c];
    if (key != null) _fieldErr.remove(key);
  }

  // 대략적인 위치만 공개 — 주소칸 바로 아래. 여기 말고 '선택 정보' 안으로
  // 넣으면 접혀 있어서 못 보고 지나간다. 학교·공공 체육관을 빌려 쓰는 팀은
  // 정확한 핀이 그대로 민원이 되기 때문에, 등록하는 그 자리에서 보여야 한다.
  Widget _areaOnlyRow() => Padding(
    key: _areaKey,
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          onTap: () => setState(() => _areaOnly = !_areaOnly),
          child: Row(
            children: [
              SizedBox(
                width: 24,
                height: 24,
                child: Checkbox(
                  value: _areaOnly,
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  onChanged: (v) => setState(() => _areaOnly = v ?? false),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  t('reg_area_only'),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: NurungjiColors.brown,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_areaOnly)
          Padding(
            padding: const EdgeInsets.only(left: 32, top: 2),
            child: Text(
              t('reg_area_only_desc'),
              style: const TextStyle(
                fontSize: 12,
                height: 1.45,
                color: Color(0xFF888888),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _addressRow({String? error}) {
    final picked = _lat != null && _lng != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        TextField(
          controller: _address,
          // 주소를 직접 고치면 이전 좌표 무효화(웹 동일) → 재검색/피커 유도
          onChanged: (_) {
            if (_lat != null || _fieldErr.containsKey('address')) {
              setState(() {
                _lat = null;
                _lng = null;
                _unconfirmedGeo = null;
                _fieldErr.remove('address');
              });
            }
          },
          decoration: InputDecoration(
            hintText: t('cf_addr_hint'),
            errorText: error,
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _geocoding ? null : _geocode,
                icon: _geocoding
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search, size: 18),
                label: Text(t('f_addr_search')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _pickLocation,
                icon: const Icon(Icons.map_outlined, size: 18),
                label: Text(t('f_addr_map')),
              ),
            ),
          ],
        ),
        if (picked)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(
              children: [
                const Icon(
                  Icons.check_circle,
                  size: 16,
                  color: NurungjiColors.teal,
                ),
                const SizedBox(width: 4),
                Text(
                  '${t('f_loc_set')} (${_lat!.toStringAsFixed(5)}, ${_lng!.toStringAsFixed(5)})',
                  style: const TextStyle(
                    fontSize: 12,
                    color: NurungjiColors.brown,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
