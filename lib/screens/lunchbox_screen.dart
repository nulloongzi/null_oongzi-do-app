// lunchbox_screen.dart — 내 도시락(찜한 팀 5칸 + 커스텀 + 식단표). 웹 lunchbox.js 포팅.
// 웹처럼 화면 중앙 팝업 모달(딤 blur + slideUp 스프링)로 표시.
import 'package:flutter/material.dart';
import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/analytics.dart';
import '../services/data_repository.dart';
import '../services/friend_share_service.dart' hide clubEvents;
import '../services/friends_service.dart';
import '../services/i18n.dart';
import '../services/lunchbox_service.dart';
import '../services/my_places.dart';
import '../services/my_week.dart';
import '../services/schedule_parse.dart';
import '../services/this_week.dart' show clubEvents;
import '../theme.dart';
import '../widgets/bounce_tap.dart';
import '../widgets/center_popup.dart';
import '../widgets/dashed_border.dart';
import '../widgets/diet_grid.dart';
import '../widgets/place_icon.dart';
import 'detail_sheet.dart';
import 'places_map_screen.dart';
import 'places_week_sheet.dart';
import '../widgets/dialog_buttons.dart';

/// 도시락 팝업: 웹 도시락 오버레이 대응 — 화면 중앙 통(카드) 모달(딤 blur + 스프링 등장).
Future<void> showLunchboxSheet(BuildContext context, {bool openDiet = false}) {
  return showFromButton(
    context,
    label: 'lunchbox',
    popup: _LunchboxModal(openDiet: openDiet),
  );
}

// 중앙 모달: 배경 blur+갈색 딤(바깥 탭 닫기) + 스프링으로 떠오르는 도시락 통.
class _LunchboxModal extends StatelessWidget {
  const _LunchboxModal({this.openDiet = false});

  /// 캡처용: 식단표를 펼친 상태로 연다(스틸 캡처가 아코디언 탭을 못 하므로).
  final bool openDiet;

  @override
  Widget build(BuildContext context) {
    // 알림(되돌리기 버튼)이 딤 뒤가 아니라 이 팝업 위에 뜨게 제 Scaffold 를 둔다
    return ScaffoldMessenger(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: CenterPopup(
          from: lunchboxFabKey,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: 340, // 웹 .lunchbox-wrapper
              maxHeight: MediaQuery.of(context).size.height * 0.9,
            ),
            child: GlassCard(
              padding: EdgeInsets.zero,
              child: SingleChildScrollView(
                padding: const EdgeInsets.symmetric(
                  horizontal: 15,
                  vertical: 20,
                ),
                child: LunchboxScreen(openDiet: openDiet),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// 캡처 시연용: 식단표 아코디언을 **밖에서** 펼치라는 신호(값이 바뀌면 펼친다).
/// 시연 흐름은 손으로 버튼을 못 누른다. 시트를 닫았다 다시 여는 방법도 있지만
/// 그러면 슬라이드다운/업이 끼어 어색하다 — 사용자가 버튼을 눌렀을 때와 똑같은
/// 펼침 애니메이션이 나오는 게 시연 영상에 맞다.
final ValueNotifier<int> lunchboxDietOpenSignal = ValueNotifier<int>(0);

class LunchboxScreen extends StatefulWidget {
  const LunchboxScreen({super.key, this.openDiet = false});

  /// 캡처용: 식단표 아코디언을 처음부터 펼친 상태로.
  final bool openDiet;

  @override
  State<LunchboxScreen> createState() => _LunchboxScreenState();
}

class _LunchboxScreenState extends State<LunchboxScreen> {
  final _svc = LunchboxService();
  final _repo = DataRepository();
  LunchboxData? _data;
  final Map<String, Club> _clubs = {};
  MyPlaces _places = MyPlaces(); // 내 장소와 내 일정(이 기기에만)
  List<PickupSpot> _spots = const []; // 추천에 쓴다
  bool _loading = true;
  late bool _showDiet = widget.openDiet;
  int? _selectedSlot; // 순서 바꾸기: 선택된 칸
  bool _editing = false; // 편집 모드(순서변경·빼기 활성)

  List<String> get _placeholders => [
    t('lb_slot_rice'),
    t('lb_slot_soup'),
    t('lb_slot_side1'),
    t('lb_slot_side2'),
    t('lb_slot_side3'),
  ];
  // (칸별 색상은 diet_grid.dart로 이동 — 벤토 셀은 채움=노랑테두리/빈칸=점선 균일 스타일)

  void _onDietSignal() {
    if (mounted && !_showDiet) setState(() => _showDiet = true);
  }

  @override
  void dispose() {
    lunchboxDietOpenSignal.removeListener(_onDietSignal);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    lunchboxDietOpenSignal.addListener(_onDietSignal);
    _load();
  }

  Future<void> _load() async {
    // 로그인 전(익명 포함)이면 null → 기기에 담긴 도시락(웹 localStorage 폴백과 같음)
    final uid = LunchboxService.ownerUid();
    try {
      final results = await Future.wait([_repo.loadClubs(), _svc.load(uid)]);
      final clubs = results[0] as List<Club>;
      _clubs
        ..clear()
        ..addEntries(clubs.map((c) => MapEntry(c.id, c)));
      _data = results[1] as LunchboxData;
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
    // 도시락을 먼저 보이고, 식단표의 내 일정과 추천은 읽히는 대로 채운다
    final places = await MyPlaces.load();
    if (places.planned) await _loadSpots();
    if (mounted) setState(() => _places = places);
  }

  Future<void> _loadSpots() async {
    if (_spots.isNotEmpty) return;
    try {
      _spots = await _repo.loadPickups();
    } catch (_) {
      // 못 읽으면 동호회만 추천한다
    }
  }

  LatLng get _center => _places.list.isEmpty
      ? (lat: 37.5559, lng: 127.0838)
      : _places.list[placeHome(_places.list, _places.me?.rows ?? [])].at;

  // ── 내 일정 ──
  Future<void> _editWeek() async {
    await _loadSpots();
    if (!mounted) return;
    final saved = await editPlaceWeek(
      context,
      data: _places,
      clubs: _clubs.values.toList(),
      spots: _spots,
      center: _center,
      saveLabel: 'wk_keep',
    );
    if (mounted) setState(() => _showDiet = _showDiet || saved);
  }

  // 추천 칸 → 그 요일의 지도. 닫으면 이 식단표로 돌아온다
  Future<void> _openDay(String day) async {
    Track.event('diet_day');
    final hit = await Navigator.push<PlaceHit>(
      context,
      MaterialPageRoute(
        builder: (_) => PlacesMapScreen(
          data: _places,
          clubs: _clubs.values.toList(),
          spots: _spots,
          center: _center,
          day: day,
        ),
      ),
    );
    if (!mounted) return;
    if (hit == null) {
      setState(() {}); // 지도에서 일정을 고쳤을 수 있다
      return;
    }
    Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
    openHitRequest.value = hit;
  }

  void _snack(String m) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
    }
  }

  Future<bool> _save() async {
    final uid = LunchboxService.ownerUid();
    final d = _data;
    if (d == null) return false;
    try {
      await _svc.save(uid, d);
      return true;
    } catch (e) {
      debugPrint('lunchbox save: $e');
      _snack(t('lb_save_err'));
      return false;
    }
  }

  Future<void> _removeSlot(int i) async {
    final d = _data;
    if (d == null) return;
    final prev = d.bookmarks[i];
    setState(() {
      d.bookmarks[i] = null;
      _selectedSlot = null;
    });
    if (!mounted) return;
    // 묻지 않고 바로 빼고, 되돌릴 기회를 준다(웹 deleteSlot 과 같음)
    final bar = ScaffoldMessenger.of(context)..hideCurrentSnackBar();
    bar.showSnackBar(
      SnackBar(
        content: Text(t('lb_removed')),
        duration: const Duration(seconds: 5),
        persist: false,
        action: SnackBarAction(
          label: t('undo'),
          onPressed: () => _putBack(i, prev),
        ),
      ),
    );
    if (!await _save() && mounted) {
      setState(() => d.bookmarks[i] = prev); // 저장 실패 → 롤백
    }
  }

  Future<void> _putBack(int i, String? team) async {
    final d = _data;
    if (d == null || !mounted) return;
    // 그새 그 칸을 채웠으면 빈칸으로
    final at = d.bookmarks[i] == null ? i : d.bookmarks.indexOf(null);
    if (at < 0) return;
    setState(() => d.bookmarks[at] = team);
    if (!await _save() && mounted) setState(() => d.bookmarks[at] = null);
  }

  // 탭 1: 칸 선택, 탭 2: 두 칸 스왑(순서 변경) → 저장.
  Future<void> _onSlotTap(int i) async {
    final d = _data;
    if (d == null) return;
    if (_selectedSlot == null) {
      if (d.bookmarks[i] == null) return; // 빈 칸은 선택 시작 불가
      setState(() => _selectedSlot = i);
      return;
    }
    if (_selectedSlot == i) {
      setState(() => _selectedSlot = null); // 같은 칸 다시 → 해제
      return;
    }
    final from = _selectedSlot!;
    final a = d.bookmarks[from];
    final b = d.bookmarks[i];
    d.bookmarks[from] = b;
    d.bookmarks[i] = a;
    setState(() => _selectedSlot = null);
    if (!await _save() && mounted) {
      setState(() {
        d.bookmarks[from] = a; // 저장 실패 → 롤백
        d.bookmarks[i] = b;
      });
    }
  }

  Future<void> _addCustom() async {
    final uid = LunchboxService.ownerUid();
    final v = await _addCustomDialog();
    if (v == null) return;
    final err = await _svc.addCustomTeam(uid, v.name, v.sched);
    if (err != null) {
      _snack(err);
      return;
    }
    await _load();
    _snack(t('lb_added_custom'));
  }

  // 직접 담기: 이름·시간을 한 팝업에서(웹 lunchbox.js addCustomTeam 의 nzPrompt 와 같은 칸·문구).
  // 빈 칸은 팝업을 닫지 않고 그 칸 아래에 알린다.
  Future<({String name, String sched})?> _addCustomDialog() {
    final name = TextEditingController();
    final sched = TextEditingController();
    String? nameErr;
    String? schedErr;
    return showDialog<({String name, String sched})>(
      context: context,
      builder: (dctx) => StatefulBuilder(
        builder: (dctx, setLocal) => AlertDialog(
          title: Text(t('lb_add_title')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: name,
                autofocus: true,
                maxLength: 40,
                onChanged: (_) {
                  if (nameErr != null) setLocal(() => nameErr = null);
                },
                decoration: InputDecoration(
                  labelText: t('lb_add_name_label'),
                  hintText: t('lb_add_name_hint'),
                  errorText: nameErr,
                ),
              ),
              TextField(
                controller: sched,
                maxLength: 60,
                onChanged: (_) {
                  if (schedErr != null) setLocal(() => schedErr = null);
                },
                decoration: InputDecoration(
                  labelText: t('lb_add_time_label'),
                  hintText: t('lb_add_sched_hint'),
                  errorText: schedErr,
                ),
              ),
            ],
          ),
          actions: dialogButtons([
            DialogBtn.ghost(t('cancel'), onPressed: () => Navigator.pop(dctx)),
            DialogBtn.primary(
              t('lb_add_btn'),
              onPressed: () {
                final n = name.text.trim();
                final s = sched.text.trim();
                setLocal(() {
                  nameErr = n.isEmpty ? t('lb_add_name_empty') : null;
                  schedErr = s.isEmpty ? t('lb_add_time_empty') : null;
                });
                if (nameErr == null && schedErr == null) {
                  Navigator.pop(dctx, (name: n, sched: s));
                }
              },
            ),
          ]),
        ),
      ),
    ).whenComplete(() {
      name.dispose();
      sched.dispose();
    });
  }

  ({String name, bool isCustom, List<SchedEvent> events})? _resolve(String id) {
    final d = _data;
    if (d == null) return null;
    if (d.customTeams.containsKey(id)) {
      final m = d.customTeams[id];
      final name =
          (m is Map ? m['name'] : null) as String? ?? t('lb_custom_team');
      final sched = (m is Map ? m['schedule'] : null) as String?;
      return (
        name: name,
        isCustom: true,
        events: eventsFromText(sched, overnight: true),
      );
    }
    final c = _clubs[id];
    if (c != null) {
      return (name: c.name, isCustom: false, events: clubEvents(c));
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 헤더: 도시락 🍱 + [🍙 직접추가, 🍽 편집/완료] (웹 .lb-header)
          Row(
            children: [
              Expanded(
                child: Text(
                  t('lunchbox_title'),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 20,
                    color: NurungjiColors.dark,
                  ),
                ),
              ),
              if (!_loading) ...[
                _addBtn(),
                const SizedBox(width: 8),
                _editToggle(),
              ],
            ],
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: CircularProgressIndicator()),
            )
          else ...[
            const SizedBox(height: 12),
            // 옮기는 법은 편집할 때만(웹은 끌어서 옮기고, 앱은 두 칸을 차례로 누른다)
            if (_editing)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  t(
                    _selectedSlot == null
                        ? 'lb_reorder_hint'
                        : 'lb_reorder_pick',
                  ),
                  style: const TextStyle(
                    fontSize: 12,
                    color: NurungjiColors.brown,
                  ),
                ),
              ),
            _bentoGrid(),
            const SizedBox(height: 12),
            // 식단표 토글(웹 .diet-toggle-btn): 갈색 풀폭 버튼, 열림에 따라 라벨 전환
            Row(
              children: [
                Expanded(
                  child: BounceTap(
                    onTap: () => setState(() => _showDiet = !_showDiet),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: NurungjiColors.brown,
                        borderRadius: BorderRadius.circular(16),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x4D8D6E63),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Text(
                        _showDiet ? t('lb_diet_collapse') : t('lb_diet'),
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _weekBtn(),
              ],
            ),
            // 식단표 아코디언 애니메이션(웹 height transition 대응)
            AnimatedSize(
              duration: const Duration(milliseconds: 320),
              curve: Curves.easeOutCubic,
              alignment: Alignment.topCenter,
              clipBehavior: Clip.hardEdge,
              child: _showDiet
                  ? Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: _dietGrid(),
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ],
        ],
      ),
    );
  }

  Widget _dietGrid() {
    final teams = _dietTeams();
    // 내 일정이 있으면 오늘부터 7일(그날만 뺀 일정은 빠진다), 없으면 늘 월~일
    final mine = _places.me?.rows.any((r) => r.days.isNotEmpty) ?? false;
    return DietGrid(
      teams: teams,
      blocks: _dietBlocks(teams),
      week: mine ? placeWeek() : null,
    );
  }

  // 내 일정(회색)과, 운동할 요일에 갈 수 있는 곳의 수(점선 칸)
  List<DietBlock> _dietBlocks(List<DietTeam> teams) {
    final all = _places.me;
    if (all == null) return const [];
    final me = all.next7();
    String when(String day, int start, int end) =>
        '${i18nDay(day)} ${placeClock(start)}~${placeClock(end)}';
    SchedEvent at(String day, int start, int end) =>
        SchedEvent(day, start / 60, end / 60);
    final out = <DietBlock>[];
    for (final w in placeWeek()) {
      final day = w.day;
      if (_places.planned && all.playOn(w)) {
        final found = findForDay(
          _clubs.values.toList(),
          _spots,
          list: _places.list,
          me: me,
          day: day,
          mode: _places.mode,
        );
        final taken = [
          for (final team in teams)
            for (final e in team.events)
              if (e.day == day)
                (start: (e.start * 60).round(), end: (e.end * 60).round()),
        ];
        for (final c in placeCells(found, taken)) {
          out.add(
            DietBlock(
              at: at(day, c.start, c.end),
              count: c.count,
              label:
                  '${when(day, c.start, c.end)} ${tf('pl_found', {'n': '${c.count}'})}',
              onTap: () => _openDay(day),
            ),
          );
        }
      }
      for (final b in placeBusy(me.rows, day)) {
        final spot = _places.list.elementAtOrNull(
          b.row.place < 0 ? _places.list.length : b.row.place,
        );
        out.add(
          DietBlock(
            at: at(day, b.start, b.end),
            icon: spot == null ? null : placeIcon(spot.name),
            label:
                '${spot?.name ?? t('wk_title')} ${when(day, b.start, b.end)}',
            onTap: _editWeek,
          ),
        );
      }
    }
    return out;
  }

  List<DietTeam> _dietTeams() {
    final out = <DietTeam>[];
    final d = _data;
    if (d == null) return out;
    for (var i = 0; i < 5; i++) {
      final id = d.bookmarks[i];
      if (id == null) continue;
      final r = _resolve(id);
      if (r == null) continue;
      out.add(
        DietTeam(
          name: r.name,
          isCustom: r.isCustom,
          slotIdx: i,
          events: r.events,
        ),
      );
    }
    return out;
  }

  // 비편집 셀 탭 → 도시락(및 아래 모달) 닫고 해당 팀 상세 열기(웹 openClubDetail 대응).
  // 상세 패널은 route가 아닌 전역 notifier(MapScreen Stack)라, 모달을 모두 닫은 뒤
  // 루트 내비게이터 컨텍스트(pop 후에도 유효)로 연다. 커스텀/삭제된 팀은 상세 없음.
  Future<void> _openTeamDetail(int i) async {
    final id = _data?.bookmarks[i];
    if (id == null) return;
    final c = _clubs[id];
    if (c == null) return; // 커스텀 팀·삭제된 팀
    final nav = Navigator.of(context, rootNavigator: true);
    final uid = _repo.currentUid;
    // 지도에서 연 상세와 같은 대접: 운영자면 수정·삭제 버튼을 주고 관리자 신청 칸은 뺀다.
    // 예전엔 isAdmin 을 넘기지 않아 운영자가 여기서 열면 남의 팀처럼 보였다(uid별 캐시라 대개 즉시).
    final isAdmin = await _repo.isAdmin();
    if (!mounted) return;
    nav.popUntil((r) => r.isFirst); // 도시락(+프로필 경유 시 그것까지) 닫기
    // 마커 탭과 같은 대접을 해준다: 지도도 그 팀으로 옮긴다. 예전엔 시트만 뜨고
    // 지도는 그대로여서 어느 동네 팀인지 알 수 없었다(웹은 openClubDetail 안에서
    // 함께 처리하므로 원래 이 문제가 없다).
    if (c.lat != null && c.lng != null) {
      focusMapRequest.value = (lat: c.lat!, lng: c.lng!);
    }
    showClubDetail(
      nav.context,
      c,
      currentUid: uid,
      isAdmin: isAdmin,
      // 여기서 팀을 고쳐도 지도 목록이 다시 읽히게(MapScreen 의 _load 로 이어진다).
      onChanged: requestClubsReload,
    );
  }

  // 내 일정 — 식단표 버튼 옆 달력(웹 .diet-week)
  Widget _weekBtn() => Semantics(
    button: true,
    label: t('wk_title'),
    child: BounceTap(
      key: const ValueKey('lb_week'),
      onTap: _editWeek,
      child: Container(
        width: 48,
        height: 44,
        decoration: BoxDecoration(
          color: NurungjiColors.light,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x338D6E63)),
        ),
        child: const Icon(
          Icons.calendar_today_outlined,
          size: 20,
          color: NurungjiColors.dark,
        ),
      ),
    ),
  );

  // 직접추가 버튼(웹 lb-add-btn) — 연노랑 pill.
  Widget _addBtn() {
    return BounceTap(
      onTap: _addCustom,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFDE7),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0x22000000)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D5D4037),
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          t('lb_add'),
          style: const TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: NurungjiColors.dark,
          ),
        ),
      ),
    );
  }

  // 편집 토글 — 편집 모드에서만 칸 이동/스왑·빼기(웹 lb-edit-btn 대응).
  Widget _editToggle() {
    return BounceTap(
      onTap: () => setState(() {
        _editing = !_editing;
        _selectedSlot = null;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          // 흰 글자를 얹으므로 urgentInk(5.6:1). urgent 주황 위 흰 글자는 2.7:1.
          color: _editing ? NurungjiColors.urgentInk : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: _editing
                ? NurungjiColors.urgentInk
                : const Color(0x22000000),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D5D4037),
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Text(
          _editing ? '✅ ${t('lb_done')}' : '🍽 ${t('lb_edit')}',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            fontSize: 13,
            color: _editing ? Colors.white : NurungjiColors.dark,
          ),
        ),
      ),
    );
  }

  // 도시락(벤토) 그리드 — 웹 .lunchbox-grid 대응.
  // 위 줄: 반찬1·2·3(작게, 0.8fr) / 아래 줄: 밥·국(크게, 1.2fr).
  Widget _bentoGrid() {
    const gap = 6.0;
    return SizedBox(
      height: 220,
      child: Column(
        children: [
          Expanded(
            flex: 8, // 0.8fr
            child: Row(
              children: [
                Expanded(child: _cell(2)),
                const SizedBox(width: gap),
                Expanded(child: _cell(3)),
                const SizedBox(width: gap),
                Expanded(child: _cell(4)),
              ],
            ),
          ),
          const SizedBox(height: gap),
          Expanded(
            flex: 12, // 1.2fr
            child: Row(
              children: [
                Expanded(child: _cell(0)),
                const SizedBox(width: gap),
                Expanded(child: _cell(1)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // 벤토 셀 하나. 채움=흰 배경+노랑 테두리 / 빈칸=옅은 점선풍 / 선택=주황 테두리.
  // 밥친구 눈 스위치(웹 appendFriendEye). 편집 중엔 버튼, 평소엔 숨긴 칸에만 작은 표시.
  Widget _cell(int i) => ValueListenableBuilder<FriendShareSettings>(
    valueListenable: FriendsHub.instance.share,
    builder: (_, _, _) => _cellBody(i),
  );

  Widget _friendEye(String id, bool hidden) {
    final icon = Container(
      width: _editing ? 24 : 20,
      height: _editing ? 24 : 20,
      decoration: const BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: Color(0x2E5D4037),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Icon(
        hidden ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 14,
        color: hidden ? const Color(0xFFA99A8C) : const Color(0xFF6D5443),
      ),
    );
    final label = t(hidden ? 'lb_eye_off' : 'lb_eye_on');
    return Positioned(
      top: 3,
      left: 3,
      child: _editing
          ? Semantics(
              button: true,
              label: label,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () =>
                    FriendsHub.instance.setHidden(id, !hidden).catchError((_) {
                      if (mounted) _snack(t('fr_err_generic'));
                    }),
                child: icon,
              ),
            )
          : Semantics(label: label, child: icon),
    );
  }

  Widget _cellBody(int i) {
    final id = _data?.bookmarks[i];
    final hub = FriendsHub.instance;
    final signedIn = hub.state.value.uid != null;
    final hidden =
        id != null && signedIn && hub.share.value.hidden.contains(id);
    final r = id == null ? null : _resolve(id);
    final filled = id != null;
    final selected = _selectedSlot == i;
    final label = !filled
        ? _placeholders[i]
        : (r == null
              ? t('deleted_team')
              : (r.isCustom ? '🍙 ${r.name}' : r.name));

    final Color bg;
    final Border? border;
    if (selected) {
      bg = const Color(0xFFFFECB3);
      border = Border.all(color: NurungjiColors.urgent, width: 2);
    } else if (filled) {
      bg = Colors.white;
      border = Border.all(color: NurungjiColors.yellow, width: 2);
    } else {
      bg = const Color(0x80FFFDE7); // 옅은 아이보리
      border = null; // 점선은 아래 DashedBorder 가 그린다
    }

    return BounceTap(
      // 편집: 선택→스왑 / 비편집: 채워진 클럽 셀 탭 → 팀 상세(웹 openClubDetail)
      onTap: _editing
          ? () => _onSlotTap(i)
          : (filled ? () => _openTeamDetail(i) : null),
      child: DashedBorder(
        enabled: border == null, // 웹 .lb-cell.empty
        radius: 16,
        child: Container(
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(16),
            border: border,
            boxShadow: filled && !selected
                ? const [
                    BoxShadow(
                      color: Color(0x0F5D4037),
                      blurRadius: 8,
                      offset: Offset(0, 3),
                    ),
                  ]
                : null,
          ),
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 4,
                  ),
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: filled ? 13 : 12, // 빈칸=웹 .lb-cell.empty 12px
                      height: 1.4,
                      fontWeight: filled ? FontWeight.w700 : FontWeight.w600,
                      color: filled
                          ? NurungjiColors.dark.withValues(
                              alpha: hidden ? 0.6 : 1,
                            )
                          : const Color(0xFFBCAAA4),
                    ),
                  ),
                ),
              ),
              if (filled && signedIn && (_editing || hidden))
                _friendEye(id, hidden),
              if (filled && _editing)
                Positioned(
                  top: 3,
                  right: 3,
                  child: Semantics(
                    button: true,
                    label: t('lb_remove'),
                    child: GestureDetector(
                      onTap: () => _removeSlot(i),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 22,
                        height: 22,
                        decoration: const BoxDecoration(
                          color: Color(0xFFFF5252),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Color(0x66FF5252),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 14,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
