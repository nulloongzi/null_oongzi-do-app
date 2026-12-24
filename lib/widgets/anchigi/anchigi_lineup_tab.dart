// anchigi_lineup_tab.dart — 배치 탭. 스케줄·설정, 뽑기, 결과 표시, 과거 라운드.
// 결과가 나오면 설정 카드가 접혀 결과가 위로 올라온다(원본 UX).
import 'package:flutter/material.dart';

import '../../models/anchigi/anchigi_constants.dart';
import '../../models/anchigi/anchigi_round.dart';
import '../../models/anchigi/anchigi_schedule.dart';
import '../../services/anchigi/anchigi_solver.dart';
import '../../services/anchigi/anchigi_store.dart';
import '../../services/i18n.dart';
import '../../theme.dart';
import 'anchigi_common.dart';
import 'anchigi_court.dart';
import 'anchigi_image_dialog.dart';

class AnchigiLineupTab extends StatefulWidget {
  final AnchigiStore store;

  /// 온보딩에서 명단 탭으로 보낼 때.
  final VoidCallback onGoRoster;

  const AnchigiLineupTab({
    super.key,
    required this.store,
    required this.onGoRoster,
  });

  @override
  State<AnchigiLineupTab> createState() => _AnchigiLineupTabState();
}

class _AnchigiLineupTabState extends State<AnchigiLineupTab> {
  /// 뽑은 뒤 뽑기 버튼 위치로 돌아오기 위한 앵커(맨 위로 튀지 않게).
  final _drawKey = GlobalKey();

  /// 코트 보기에서 지금 보고 있는 경기 번호.
  int _gameTab = 0;

  AnchigiStore get s => widget.store;

  /// 진단 사유를 사람이 읽는 문장으로.
  String _reasonText(InfeasibleReason r) {
    final p = r.params;
    return switch (r.kind) {
      'short' => tf('ag_dg_short', {
        'mc': p['mc'] ?? '',
        'n': p['n'] ?? '',
        'gap':
            '${(int.tryParse(p['mc'] ?? '0') ?? 0) - (int.tryParse(p['n'] ?? '0') ?? 0)}',
      }),
      'only' => tf('ag_dg_only', {
        'pos': t('ag_posx_${p['pos']}'),
        'cnt': p['cnt'] ?? '',
        'names': p['names'] ?? '',
        'max': p['max'] ?? '',
        'bench': p['bench'] ?? '',
      }),
      'few' => tf('ag_dg_few', {
        'pos': t('ag_posx_${p['pos']}'),
        'able': p['able'] ?? '',
        'min': p['min'] ?? '',
      }),
      'abc' => tf('ag_dg_abc', {
        'ranges': p['ranges'] ?? '',
        'n': p['n'] ?? '',
      }),
      _ => t('ag_dg_generic'),
    };
  }

  /// 지금 시각이 어느 경기에 해당하는지. 없으면 -1.
  int _currentGameIndex(int rnd, int n) {
    final now = DateTime.now();
    final mins = now.hour * 60 + now.minute;
    for (var i = 0; i < n; i++) {
      if (mins >= s.schedule.gameStartMin(rnd, i, s.nGames) &&
          mins < s.schedule.gameEndMin(rnd, i, s.nGames)) {
        return i;
      }
    }
    return -1;
  }

  Future<void> _draw({bool day = false}) async {
    await (day ? s.drawDay() : s.draw());
    if (!mounted) return;
    final cur = s.current;
    if (cur != null) {
      // 뽑으면 지금 시각의 경기로 맞춘다.
      final now = _currentGameIndex(cur.round, cur.games.length);
      setState(() => _gameTab = now >= 0 ? now : 0);
    }
    // 결과가 길어도 뽑기 버튼이 보이는 자리로 되돌린다.
    final ctx = _drawKey.currentContext;
    if (ctx != null && ctx.mounted) {
      await Scrollable.ensureVisible(
        ctx,
        duration: const Duration(milliseconds: 300),
        alignment: 0.1,
      );
    }
  }

  Future<void> _pickTime(
    String label,
    String cur,
    ValueChanged<String> set,
  ) async {
    final m = parseTime(cur) ?? 0;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      helpText: label,
    );
    if (picked == null) return;
    set(formatTime(picked.hour * 60 + picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    if (s.players.isEmpty) return _onboarding();

    final cur = s.current;
    // 뽑기가 아예 실패한 경우만 오류, 인원이 모자란 것은 안내로 보여준다.
    final failed = s.failure.isNotEmpty;
    final diag = failed ? s.failure : s.diagnosis;

    return Column(
      children: [
        Expanded(child: _scroll(cur, failed, diag)),
        // 다시 뽑기 · 확정은 화면 아래 고정 — 코트를 끝까지 내리지 않아도 누를 수 있게.
        if (cur != null) _actionBar(),
      ],
    );
  }

  Widget _scroll(RoundResult? cur, bool failed, List<InfeasibleReason> diag) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
      children: [
        // 결과가 있으면 설정을 접어 결과를 위로 올린다.
        _scheduleCard(open: cur == null),
        _settingsCard(open: cur == null),
        if (failed)
          AgMessage(diag.map(_reasonText).join('\n\n'), kind: AgMsgKind.err)
        else if (s.shortHanded)
          AgMessage(
            '${t('ag_shortage_note')}'
            '${diag.isEmpty ? '' : '\n\n${diag.map(_reasonText).join('\n\n')}'}',
          ),
        _drawCard(),
        if (cur != null) ..._result(cur),
        if (cur?.next?.isNotEmpty ?? false) ..._next(cur!.next!),
        if (s.pastRounds.isNotEmpty) ..._past(),
      ],
    );
  }

  // ── 빈 상태 ───────────────────────────────────────────────────────────────

  Widget _onboarding() => ListView(
    padding: const EdgeInsets.fromLTRB(14, 24, 14, 40),
    children: [
      AgCard(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t('ag_intro_title'),
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: NurungjiColors.dark,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              t('ag_hero_sub'),
              style: const TextStyle(
                fontSize: 13,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: NurungjiColors.brown,
              ),
            ),
            const SizedBox(height: 18),
            _step(1, t('ag_intro_s1')),
            _step(2, t('ag_intro_s2')),
            _step(3, t('ag_intro_s3')),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: widget.onGoRoster,
                child: Text(t('ag_intro_go')),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _step(int n, String text) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: NurungjiColors.yellow,
            shape: BoxShape.circle,
          ),
          child: Text(
            '$n',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w900,
              color: NurungjiColors.dark,
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: NurungjiColors.dark,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  // ── 스케줄 ────────────────────────────────────────────────────────────────

  Widget _scheduleCard({required bool open}) {
    final mr = s.maxRounds;
    final lastEnd = mr > 0
        ? formatTime(s.schedule.gameEndMin(mr, s.nGames - 1, s.nGames))
        : '—';

    return AgFoldCard(
      title: t('ag_card_time'),
      trailing: '${s.schedule.warmup}–${s.schedule.end}',
      initiallyExpanded: open,
      children: [
        Row(
          children: [
            Expanded(
              child: _timeField(
                t('ag_lb_start'),
                s.schedule.start,
                (v) => s.setSchedule(start: v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _timeField(
                t('ag_lb_gamestart'),
                s.schedule.warmup,
                (v) => s.setSchedule(warmup: v),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _timeField(
                t('ag_lb_end'),
                s.schedule.end,
                (v) => s.setSchedule(end: v),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _numField(t('ag_lb_pergame'), s.schedule.perGame, const [
                10,
                12,
                15,
                20,
                25,
                30,
              ], (v) => s.setSchedule(perGame: v)),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _numField(t('ag_lb_rest'), s.schedule.rest, const [
                0,
                5,
                10,
                15,
                20,
              ], (v) => s.setSchedule(rest: v)),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          '${t('ag_est')} $mr${t('ag_round_unit')} · '
          '${t('ag_ends')} $lastEnd',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: NurungjiColors.brown,
          ),
        ),
      ],
    );
  }

  Widget _timeField(String label, String value, ValueChanged<String> onSet) =>
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: NurungjiColors.brown,
            ),
          ),
          const SizedBox(height: 4),
          GestureDetector(
            onTap: () => _pickTime(label, value, onSet),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0x22000000)),
              ),
              child: Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: NurungjiColors.dark,
                ),
              ),
            ),
          ),
        ],
      );

  Widget _numField(
    String label,
    int value,
    List<int> options,
    ValueChanged<int> onSet,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: NurungjiColors.brown,
        ),
      ),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: const Color(0x22000000)),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<int>(
            value: options.contains(value) ? value : options.first,
            isExpanded: true,
            isDense: true,
            padding: const EdgeInsets.symmetric(vertical: 8),
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: NurungjiColors.dark,
              fontFamily: 'Pretendard',
            ),
            items: [
              for (final o in options)
                DropdownMenuItem(value: o, child: Text('$o')),
            ],
            onChanged: (v) {
              if (v != null) onSet(v);
            },
          ),
        ),
      ),
    ],
  );

  // ── 설정 ──────────────────────────────────────────────────────────────────

  Widget _settingsCard({required bool open}) {
    final (lo, hi) = s.benchRange;
    final tplList = templatesOfSport(s.sport, s.tactic);
    return AgFoldCard(
      title: t('ag_card_settings'),
      trailing:
          '${t('ag_sport_${s.sport}')}'
          '${s.sport == 'v6' ? ' ${s.tactic}' : ''} · '
          '${t(s.prio == 'variety' ? 'ag_prio_variety' : 'ag_prio_custom')}'
          '${s.sport == 'v9' && s.mode == 'free' && s.teamCounts.any((n) => n < kTeamSizeMax) ? ' · ${s.teamCounts.join(':')}' : ''}'
          '${s.tryAll ? ' · ${t('ag_tryall_btn')}' : ''}'
          '${s.useTags ? ' · ${t('ag_tags_btn')}' : ''}',
      initiallyExpanded: open,
      children: [
        _label(t('ag_sport_title')),
        AgSegmented(
          options: [
            for (final sp in kSports)
              (
                value: sp,
                label: t('ag_sport_$sp'),
                sub: t('ag_sport_${sp}_sub'),
              ),
          ],
          selected: s.sport,
          onChanged: s.setSport,
        ),
        const SizedBox(height: 14),
        // 6인제는 전술로, 9인제는 속공 수(포메이션)로 자리 구성이 갈린다.
        if (s.sport == 'v6') ...[
          _label(t('ag_tactic_title')),
          AgSegmented(
            options: [
              for (final tc in kTactics)
                (
                  value: tc,
                  label: t('ag_tactic_${tc.replaceAll('-', '')}'),
                  sub: t('ag_tactic_${tc.replaceAll('-', '')}_sub'),
                ),
            ],
            selected: s.tactic,
            onChanged: s.setTactic,
          ),
          const SizedBox(height: 6),
          _hint(t('ag_tactic_hint')),
        ] else ...[
          _label(t('ag_form_title')),
          for (final tpl in templatesOfSport('v9')) ...[
            _formChip(tpl),
            const SizedBox(height: 6),
          ],
          _hint(t('ag_form_hint')),
        ],
        const SizedBox(height: 14),
        AgSegmented(
          options: [
            (value: 'abc', label: t('ag_mode_abc'), sub: t('ag_mode_abc_sub')),
            (
              value: 'free',
              label: t('ag_mode_free'),
              sub: t('ag_mode_free_sub'),
            ),
          ],
          selected: s.mode,
          onChanged: s.setMode,
        ),
        if (s.sport == 'v9' && s.mode == 'free') ...[
          const SizedBox(height: 14),
          _label(t('ag_tsize_title')),
          for (var k = 0; k < 2; k++) ...[
            Row(
              children: [
                SizedBox(
                  width: 22,
                  child: Text(
                    kTeamName[k],
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: NurungjiColors.brown,
                    ),
                  ),
                ),
                Expanded(
                  child: _pickRow(
                    values: const [2, 3, 4, 5, 6, 7, 8, 9],
                    selected: s.teamCounts[k],
                    onTap: (n) => s.setTeamCount(k, n),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
          ],
          _hint(t('ag_tsize_hint')),
        ],
        const SizedBox(height: 14),
        _label(t('ag_prio_title')),
        AgSegmented(
          options: [
            (
              value: 'custom',
              label: t('ag_prio_custom'),
              sub: t('ag_prio_custom_sub'),
            ),
            (
              value: 'variety',
              label: t('ag_prio_variety'),
              sub: t('ag_prio_variety_sub'),
            ),
          ],
          selected: s.prio,
          onChanged: s.setPrio,
        ),
        const SizedBox(height: 6),
        _hint(t('ag_prio_hint')),
        const SizedBox(height: 14),
        _toggleChip(
          t('ag_tryall_btn'),
          t('ag_tryall_sub'),
          on: s.tryAll,
          onChanged: s.setTryAll,
        ),
        const SizedBox(height: 6),
        _hint(t('ag_tryall_hint')),
        const SizedBox(height: 14),
        // 자주 만지지 않는 것들은 한 겹 내린다 — 설정 카드가 길어지지 않게.
        AgFoldCard(
          title: t('ag_adv_title'),
          trailing:
              '${t('ag_flex_title')} ${s.flexSlotsEffective} · '
              '${s.nGames}${t('ag_game_word')}',
          initiallyExpanded: false,
          children: [
            _label(t('ag_flex_title')),
            _pickRow(
              values: const [0, 1, 2, 3, 4, 5, 6, 7, 8, 9],
              selected: s.flexSlotsEffective,
              onTap: s.setFlexSlots,
            ),
            const SizedBox(height: 6),
            _hint(t('ag_flex_hint')),
            const SizedBox(height: 14),
            _label(t('ag_games_count')),
            _pickRow(
              values: const [1, 2, 3, 4, 5, 6],
              selected: s.nGames,
              onTap: s.setNGames,
            ),
            if (s.sport == 'v6' && tplList.length > 1) ...[
              const SizedBox(height: 14),
              _label(t('ag_tpl_title')),
              const SizedBox(height: 6),
              Row(
                children: [
                  for (final tpl in tplList) ...[
                    Expanded(child: _tplChip(tpl)),
                    if (tpl != tplList.last) const SizedBox(width: 6),
                  ],
                ],
              ),
            ],
          ],
        ),
        const SizedBox(height: 4),
        // 추가 기능 — 늘 쓰지는 않는 것. 기본은 꺼져 있다.
        AgFoldCard(
          title: t('ag_extra_title'),
          trailing: '${t('ag_tags_btn')} ${t(s.useTags ? 'ag_on' : 'ag_off')}',
          initiallyExpanded: s.useTags,
          children: [
            _toggleChip(
              t('ag_tags_btn'),
              t('ag_tags_sub'),
              on: s.useTags,
              onChanged: s.setUseTags,
            ),
            const SizedBox(height: 6),
            _hint(t('ag_tags_hint')),
            if (s.useTags) ...[
              const SizedBox(height: 14),
              _label(t('ag_gk_title')),
              _gameKindChips(),
              const SizedBox(height: 6),
              _hint(t('ag_gk_hint')),
            ],
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            AgStatChip(
              label: t('ag_attend'),
              value: '${s.present.length}${t('ag_people')}',
            ),
            const SizedBox(width: 8),
            AgStatChip(
              label: t('ag_bench_per'),
              value: lo == hi
                  ? '$hi${t('ag_people')}'
                  : '$lo~$hi${t('ag_people')}',
            ),
          ],
        ),
      ],
    );
  }

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w800,
        color: NurungjiColors.dark,
      ),
    ),
  );

  Widget _hint(String text) => Text(
    text,
    style: const TextStyle(
      fontSize: 11,
      height: 1.5,
      fontWeight: FontWeight.w600,
      color: NurungjiColors.brown,
    ),
  );

  /// 숫자 하나를 고르는 칩 줄(실험 자리 · 경기 수).
  Widget _pickRow({
    required List<int> values,
    required int selected,
    required ValueChanged<int> onTap,
  }) => Row(
    children: [
      for (var i = 0; i < values.length; i++) ...[
        Expanded(
          child: GestureDetector(
            onTap: () => onTap(values[i]),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 7),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected == values[i]
                    ? NurungjiColors.yellow
                    : NurungjiColors.chipBg,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Text(
                '${values[i]}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: selected == values[i]
                      ? NurungjiColors.dark
                      : NurungjiColors.chipFg,
                ),
              ),
            ),
          ),
        ),
        if (i != values.length - 1) const SizedBox(width: 4),
      ],
    ],
  );

  /// 9인제 포메이션 한 줄(여러 개 켜 두면 그중에서 골라 쓴다).
  /// 켜고 끄는 한 칸(신청 포지션 다 해보기 · 추가 기능).
  Widget _toggleChip(
    String label,
    String sub, {
    required bool on,
    required ValueChanged<bool> onChanged,
  }) {
    return Semantics(
      button: true,
      toggled: on,
      child: GestureDetector(
        onTap: () => onChanged(!on),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
          decoration: BoxDecoration(
            color: on ? NurungjiColors.yellow : NurungjiColors.chipBg,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: on ? NurungjiColors.dark : NurungjiColors.chipFg,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                sub,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: on
                      ? NurungjiColors.dark.withValues(alpha: .7)
                      : NurungjiColors.brown,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// 경기 순번마다 혼성 → 남자겜 → 여자겜(누를 때마다 바뀐다).
  Widget _gameKindChips() => Wrap(
    spacing: 6,
    runSpacing: 6,
    children: [
      for (var gi = 0; gi < s.nGames; gi++)
        Semantics(
          button: true,
          child: GestureDetector(
            onTap: () => s.cycleGameKind(gi),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
              decoration: BoxDecoration(
                color: s.kindOf(gi).isEmpty
                    ? NurungjiColors.chipBg
                    : NurungjiColors.yellow,
                borderRadius: BorderRadius.circular(11),
              ),
              child: Text(
                '${gi + 1}${t('ag_game_word')} · ${_kindName(s.kindOf(gi))}',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: s.kindOf(gi).isEmpty
                      ? NurungjiColors.chipFg
                      : NurungjiColors.dark,
                ),
              ),
            ),
          ),
        ),
    ],
  );

  String _kindName(String kind) => t('ag_gk_${kind.isEmpty ? 'mix' : kind}');

  Widget _formChip(AnchigiTemplate tpl) {
    final on = s.allowed.contains(tpl.id);
    return GestureDetector(
      onTap: () => s.toggleTemplate(tpl.id),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 12),
        decoration: BoxDecoration(
          color: on ? NurungjiColors.yellow : NurungjiColors.chipBg,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Row(
          children: [
            Text(
              t(tpl.labelKey),
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: on ? NurungjiColors.dark : NurungjiColors.chipFg,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t(tpl.descKey),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: on
                      ? NurungjiColors.dark.withValues(alpha: .7)
                      : NurungjiColors.brown,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tplChip(AnchigiTemplate tpl) {
    final on = s.allowed.contains(tpl.id);
    return GestureDetector(
      onTap: () => s.toggleTemplate(tpl.id),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          color: on ? NurungjiColors.yellow : NurungjiColors.chipBg,
          borderRadius: BorderRadius.circular(11),
        ),
        child: Column(
          children: [
            Text(
              t(tpl.labelKey),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: on ? NurungjiColors.dark : NurungjiColors.chipFg,
              ),
            ),
            Text(
              '${tpl.size}${t('ag_tpl_person')}',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: on ? NurungjiColors.dark : NurungjiColors.brown,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              t(tpl.descKey),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 10,
                height: 1.3,
                fontWeight: FontWeight.w600,
                color: on
                    ? NurungjiColors.dark.withValues(alpha: .7)
                    : NurungjiColors.brown,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── 뽑기 ──────────────────────────────────────────────────────────────────

  Widget _drawCard() => AgCard(
    key: _drawKey,
    child: Column(
      children: [
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: s.drawing ? null : _draw,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 16),
            ),
            child: s.drawing && !s.drawingDay
                ? Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: NurungjiColors.dark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(t('ag_drawing')),
                    ],
                  )
                : Text(
                    '🎲 ${s.round}R ${t('ag_draw_btn')}',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          t('ag_draw_hint'),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 11,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: NurungjiColors.brown,
          ),
        ),
        if (s.roundsLeft > 1) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: s.drawing ? null : () => _draw(day: true),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text(
                s.drawingDay
                    ? t('ag_day_drawing')
                    : '📅 ${t('ag_day_draw')} (${s.round}R~${s.maxRounds}R)',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t('ag_day_draw_hint'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: 11,
              height: 1.5,
              fontWeight: FontWeight.w600,
              color: NurungjiColors.brown,
            ),
          ),
        ],
      ],
    ),
  );

  // ── 결과 ──────────────────────────────────────────────────────────────────

  List<Widget> _result(RoundResult cur) {
    final relaxed = cur.budget > cur.flexAsked;
    final cores = cur.games.first.cores;
    final noC = cores != null && cores[2].isEmpty;

    return [
      AgMessage(
        '✓ ${tf('ag_ok_done', {'r': '${cur.round}'})} — '
        '${cur.mode == 'abc' ? t('ag_ok_abc') : t('ag_ok_free')}'
        '${cur.hasNeed ? '\n${t('ag_ok_done_need')}' : ''}',
        kind: AgMsgKind.ok,
      ),
      if (s.dayBalance case final b?)
        AgMessage(
          tf('ag_day_done', {
            'a': '${cur.round}',
            'b': '${cur.next!.last.round}',
            'r': '${b.restTwice}',
            'm': '${b.mates}',
            'lo': '${b.lo}',
            'hi': '${b.hi}',
          }),
        ),
      if (cur.abcFellBack) AgMessage(t('ag_abc_fallback')),
      if (cur.pinsRelaxed) AgMessage(t('ag_pin_relaxed')),
      if (s.tryAll) _tryAllNote(),
      if (relaxed) AgMessage(tf('ag_relaxed', {'n': '${cur.budget}'})),
      if (cores != null)
        AgMessage(
          '',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                t('ag_core_title'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: NurungjiColors.dark,
                ),
              ),
              const SizedBox(height: 4),
              for (var c = 0; c < 3; c++)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '${kTeamName[c]}  '
                    '${cores[c].isEmpty ? t('ag_core_none') : cores[c].map((m) => m.name).join(' · ')}',
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.5,
                      fontWeight: FontWeight.w600,
                      color: NurungjiColors.chipFg,
                    ),
                  ),
                ),
            ],
          ),
        ),
      if (noC) AgMessage(t('ag_no_c_core')),
      _timeline(cur.round, cur.games),
      _viewToggle(),
      if (s.editing) AgMessage(t('ag_edit_hint')),
      // 간단히 보기는 한 경기가 두어 줄이라 세 경기를 한눈에 둔다.
      if (s.compact)
        for (var gi = 0; gi < cur.games.length; gi++)
          _gameCard(cur.round, gi, cur.games[gi], cur.sport, live: true)
      // 코트는 한 장이 길어서 한 경기씩 본다 — 현장에서 필요한 건 지금 뛰는 경기다.
      else ...[
        _gameSelector(cur),
        _gameCard(
          cur.round,
          _gameTab.clamp(0, cur.games.length - 1),
          cur.games[_gameTab.clamp(0, cur.games.length - 1)],
          cur.sport,
          live: true,
        ),
      ],
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 0),
        child: Text(
          t('ag_confirm_hint'),
          style: const TextStyle(
            fontSize: 11,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: NurungjiColors.brown,
          ),
        ),
      ),
    ];
  }

  /// 경기 선택 — 지금 뛰는 경기에 표시를 붙인다.
  /// 다 해보기: 이번 라운드까지 쳐서 아직 안 서 본 신청 자리(웹 tryAllNote 와 같음).
  Widget _tryAllNote() {
    final left = s.untriedLeft;
    if (left.isEmpty) return AgMessage(t('ag_tryall_done'));
    return AgMessage(
      '',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t('ag_tryall_left'),
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          for (final row in left) Text('${row.name} — ${row.pos.join(' · ')}'),
        ],
      ),
    );
  }

  Widget _gameSelector(RoundResult cur) {
    final nowIdx = _currentGameIndex(cur.round, cur.games.length);
    return Padding(
      padding: const EdgeInsets.only(bottom: 11),
      child: Row(
        children: [
          for (var gi = 0; gi < cur.games.length; gi++) ...[
            Expanded(
              child: GestureDetector(
                onTap: () => setState(() => _gameTab = gi),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    color: _gameTab == gi
                        ? NurungjiColors.dark
                        : NurungjiColors.chipBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            '${gi + 1}${t('ag_game_word')}',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                              color: _gameTab == gi
                                  ? Colors.white
                                  : NurungjiColors.chipFg,
                            ),
                          ),
                          if (gi == nowIdx) ...[
                            const SizedBox(width: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 1,
                              ),
                              decoration: BoxDecoration(
                                color: NurungjiColors.urgent,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                t('ag_now_word'),
                                style: const TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      Text(
                        formatTime(
                          s.schedule.gameStartMin(cur.round, gi, s.nGames),
                        ),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: _gameTab == gi
                              ? Colors.white.withValues(alpha: .8)
                              : NurungjiColors.brown,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (gi != cur.games.length - 1) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  /// 코트로 볼지 목록으로 볼지, 그 아래 이미지로 저장 · 사람 바꾸기 — 현장에서 자주
  /// 누르니 결과 바로 위에 둔다. 웹과 같은 순서. 두 버튼은 줄을 반씩 나눠 좁은 폰에서도
  /// 나란히 있다.
  Widget _viewToggle() {
    final edit = _editButton(
      s.editing ? '✓ ${t('ag_edit_done')}' : '✎ ${t('ag_edit_btn')}',
      on: s.editing,
      onTap: () => s.setEditing(!s.editing),
    );
    final undo = s.canUndoEdit
        ? _editButton('↩ ${t('ag_edit_undo')}', onTap: s.undoEdit)
        : null;
    final buttons = [if (!s.editing) _imageButton(), ?undo, edit];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          SizedBox(
            width: 150,
            child: AgSegmented(
              options: [
                (value: 'court', label: t('ag_compact_court'), sub: null),
                (value: 'list', label: t('ag_compact_list'), sub: null),
              ],
              selected: s.compact ? 'list' : 'court',
              onChanged: (v) => s.setCompact(v == 'list'),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final (i, b) in buttons.indexed) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(child: b),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// 누적표 · 라운드 배치를 그림으로. 웹 '이미지로 저장'과 같다.
  Widget _imageButton() => _editButton(
    '🖼 ${t('ag_img_btn')}',
    onTap: () => showAnchigiImages(context, s),
  );

  Widget _editButton(
    String label, {
    bool on = false,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
        decoration: BoxDecoration(
          color: on ? NurungjiColors.yellow : NurungjiColors.chipBg,
          borderRadius: BorderRadius.circular(12),
        ),
        // 글자를 크게 쓰는 폰에서도 한 줄에 들어가게 줄인다.
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: on ? NurungjiColors.dark : NurungjiColors.chipFg,
            ),
          ),
        ),
      ),
    ),
  );

  /// 화면 아래 고정되는 다시 뽑기 · 확정.
  Widget _actionBar() => Container(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
    decoration: const BoxDecoration(
      color: NurungjiColors.light,
      border: Border(top: BorderSide(color: Color(0x22000000))),
    ),
    child: SafeArea(
      top: false,
      child: Row(
        children: [
          Expanded(
            child: OutlinedButton(
              // 하루치로 뽑은 것이면 다시 뽑을 때도 남은 하루를 통째로.
              onPressed: s.drawing
                  ? null
                  : () => _draw(day: s.current?.next != null),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              child: Text(
                s.drawing ? t('ag_drawing') : '🎲 ${t('ag_again')}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: ElevatedButton(
              onPressed: s.drawing
                  ? null
                  : () {
                      _gameTab = 0;
                      s.commit();
                    },
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(vertical: 13),
              ),
              child: Text(
                t('ag_confirm_next'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  Widget _timeline(int rnd, List<GameResult> games) => AgFoldCard(
    title: t('ag_timeline'),
    trailing:
        '${formatTime(s.schedule.gameStartMin(rnd, 0, s.nGames))}–'
        '${formatTime(s.schedule.gameEndMin(rnd, games.length - 1, s.nGames))}',
    initiallyExpanded: false,
    children: [
      _tlRow(
        '${s.schedule.start}–${s.schedule.warmup}',
        t('ag_warmup'),
        dim: true,
      ),
      for (var gi = 0; gi < games.length; gi++)
        _tlRow(
          '${formatTime(s.schedule.gameStartMin(rnd, gi, s.nGames))}'
              '–${formatTime(s.schedule.gameEndMin(rnd, gi, s.nGames))}',
          '${gi + 1}${t('ag_game_word')}'
              '${[for (final (label, who) in absentGroups(games[gi])) '   ${who.map((l) => l.name).join(', ')} $label'].join()}',
          warn: games[gi].left.isNotEmpty,
        ),
      if (s.schedule.rest > 0 && rnd < s.maxRounds)
        _tlRow(
          '${s.schedule.rest}${t('ag_min')}',
          t('ag_rest_word'),
          dim: true,
        ),
    ],
  );

  Widget _tlRow(
    String time,
    String label, {
    bool dim = false,
    bool warn = false,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 96,
          child: Text(
            time,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: dim ? NurungjiColors.brown : NurungjiColors.dark,
            ),
          ),
        ),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              height: 1.4,
              fontWeight: FontWeight.w600,
              color: warn
                  ? NurungjiColors.urgent
                  : (dim ? NurungjiColors.brown : NurungjiColors.chipFg),
            ),
          ),
        ),
      ],
    ),
  );

  /// 이 경기에 쓰인 포메이션의 수비 전환 메모(속공 2 · 3).
  String _noteOf(GameResult g) {
    final ids = g.tpls;
    if (ids == null) return '';
    final notes = <String>[];
    for (final id in ids) {
      final tpl = templateById(id);
      if (tpl == null || tpl.noteKey.isEmpty) continue;
      final n = t(tpl.noteKey);
      if (!notes.contains(n)) notes.add(n);
    }
    return notes.join('\n');
  }

  /// [live] 는 아직 확정하지 않은 배치 — 이때만 손으로 사람을 바꿀 수 있다.
  Widget _gameCard(
    int rnd,
    int gi,
    GameResult g,
    String sport, {
    bool live = false,
  }) {
    final edit = live && s.editing;
    final onSeat = edit ? (SeatRef x) => s.tapSeat(gi, x) : null;
    final seat = edit && s.editPick?.game == gi ? s.editPick!.seat : null;
    final offs = g.edited && sport == s.sport
        ? s.offSeats(g)
        : const <SlotAssign>[];
    final restIds = {
      for (final p in s.players)
        if (p.restFirst) p.id,
    };
    // ABC 모드에서 이 경기의 두 팀에 해당하는 코어를 골라 차출 표시에 쓴다.
    final pair = kPairs[gi % 3];
    final teamCores = g.cores == null
        ? null
        : [g.cores![pair[0]], g.cores![pair[1]]];

    return AgCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${gi + 1}${t('ag_game_word')}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w900,
                  color: NurungjiColors.dark,
                ),
              ),
              if (g.kind.isNotEmpty) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: NurungjiColors.yellow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    _kindName(g.kind),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: NurungjiColors.dark,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Text(
                '${formatTime(s.schedule.gameStartMin(rnd, gi, s.nGames))}'
                '–${formatTime(s.schedule.gameEndMin(rnd, gi, s.nGames))}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: NurungjiColors.brown,
                ),
              ),
              const SizedBox(width: 8),
              // 글씨를 크게 쓰는 폰에서는 다음 줄로 넘긴다.
              Expanded(
                child: Text(
                  g.edited
                      ? '✎ ${t('ag_edit_tag')}'
                      : g.fitGap < 0.35
                      ? t('ag_fitgap_even')
                      : t('ag_fitgap_off'),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: NurungjiColors.brown,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (s.compact)
            AnchigiLineupList(
              game: g,
              teamCores: teamCores,
              picked: s.picked,
              onPick: s.pick,
              onSeat: onSeat,
              seat: seat,
            )
          else
            AnchigiCourt(
              game: g,
              teamCores: teamCores,
              picked: s.picked,
              onPick: s.pick,
              onSeat: onSeat,
              seat: seat,
              sport: sport,
            ),
          if (offs.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '${t('ag_edit_off')}${offs.map((x) => '${x.name} ${t('ag_posx_${x.pos}')}').join(' · ')}',
              style: const TextStyle(
                fontSize: 11,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: NurungjiColors.urgentInk,
              ),
            ),
          ],
          if (g.relaxed.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              t('ag_relaxed_${g.relaxed}'),
              style: const TextStyle(
                fontSize: 11,
                height: 1.5,
                fontWeight: FontWeight.w700,
                color: NurungjiColors.urgent,
              ),
            ),
          ],
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${t('ag_bench_label')}  ',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: NurungjiColors.brown,
                ),
              ),
              Expanded(
                child: g.bench.isEmpty && !edit
                    ? Text(
                        t('ag_bench_none'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: NurungjiColors.brown,
                        ),
                      )
                    : Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final (i, b) in g.bench.indexed)
                            GestureDetector(
                              onTap: edit
                                  ? () => onSeat!((team: benchTeam, index: i))
                                  : () => s.pick(b.id),
                              child: Container(
                                padding: EdgeInsets.symmetric(
                                  horizontal: edit ? 10 : 8,
                                  vertical: edit ? 7 : 3,
                                ),
                                decoration: BoxDecoration(
                                  color:
                                      (edit
                                          ? seat == (team: benchTeam, index: i)
                                          : s.picked == b.id)
                                      ? NurungjiColors.yellow
                                      : NurungjiColors.chipBg,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                // ☕ 첫 경기 쉬기를 고른 사람은 첫 경기 대기에 표시
                                child: Text(
                                  gi == 0 && restIds.contains(b.id)
                                      ? '☕ ${b.name}'
                                      : b.name,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: NurungjiColors.chipFg,
                                  ),
                                ),
                              ),
                            ),
                          if (edit)
                            GestureDetector(
                              onTap: () =>
                                  onSeat!((team: benchTeam, index: -1)),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: NurungjiColors.brown,
                                  ),
                                ),
                                child: Text(
                                  '↓ ${t('ag_edit_out')}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: NurungjiColors.brown,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
              ),
            ],
          ),
          if (_noteOf(g).isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '↔ ${_noteOf(g)}',
              style: const TextStyle(
                fontSize: 11,
                height: 1.5,
                fontWeight: FontWeight.w600,
                color: NurungjiColors.brown,
              ),
            ),
          ],
          if (g.hasNeed) ...[
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${t('ag_needs_title')}  ',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: NurungjiColors.urgent,
                  ),
                ),
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final seat in [...g.need[0], ...g.need[1]])
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: NurungjiColors.urgent.withValues(alpha: .08),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: NurungjiColors.urgent.withValues(
                                alpha: .4,
                              ),
                            ),
                          ),
                          child: Text(
                            t('ag_posx_$seat'),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: NurungjiColors.urgent,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  // ── 과거 라운드 ───────────────────────────────────────────────────────────

  List<Widget> _past() {
    final rounds = s.pastRounds.reversed.toList();
    return [
      const SizedBox(height: 6),
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 8),
        child: Row(
          children: [
            Text(
              '${t('ag_past_title')} ${rounds.length}${t('ag_past_unit')}',
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w800,
                color: NurungjiColors.dark,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                t('ag_past_hint'),
                style: const TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: NurungjiColors.brown,
                ),
              ),
            ),
          ],
        ),
      ),
      // 뽑아 둔 배치가 있으면 그 위에 이미 있다.
      if (s.current == null)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Align(alignment: Alignment.centerLeft, child: _imageButton()),
        ),
      for (final r in rounds) _roundFold(r.round, r.games, r.sport),
    ];
  }

  /// 하루치로 뽑아 둔 뒤 라운드들.
  List<Widget> _next(List<RoundResult> rounds) => [
    const SizedBox(height: 14),
    Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '${t('ag_day_next_title')} ${rounds.length}${t('ag_past_unit')}',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              color: NurungjiColors.dark,
            ),
          ),
          const SizedBox(height: 4),
          _hint(t('ag_day_next_hint')),
        ],
      ),
    ),
    for (final r in rounds) _roundFold(r.round, r.games, r.sport),
  ];

  /// 라운드 하나를 접어서 — 지금 라운드가 화면을 차지해야 하니 지난 · 다음 라운드는 접어 둔다.
  Widget _roundFold(
    int round,
    List<GameResult> games,
    String sport,
  ) => AgFoldCard(
    // 확정하면 목록이 밀려 다른 라운드가 펼쳐진 채 남지 않게.
    key: ValueKey('round-$round'),
    title: '$round${t('ag_past_round_suf')}',
    trailing:
        '${formatTime(s.schedule.gameStartMin(round, 0, s.nGames))}–'
        '${formatTime(s.schedule.gameEndMin(round, games.length - 1, s.nGames))}',
    initiallyExpanded: false,
    children: [
      for (var gi = 0; gi < games.length; gi++)
        _gameCard(round, gi, games[gi], sport),
    ],
  );
}
