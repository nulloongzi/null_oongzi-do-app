// anchigi_roster_tab.dart — 명단 탭. 참석 체크, 포지션 티어 편집, 퇴장 시간, 추가/삭제.
import 'package:flutter/material.dart';

import '../../models/anchigi/anchigi_constants.dart';
import '../../models/anchigi/anchigi_player.dart';
import '../../models/anchigi/anchigi_schedule.dart';
import '../../services/anchigi/anchigi_store.dart';
import '../../services/i18n.dart';
import '../../theme.dart';
import 'anchigi_colors.dart';
import 'anchigi_common.dart';
import '../dialog_buttons.dart';

class AnchigiRosterTab extends StatefulWidget {
  final AnchigiStore store;

  const AnchigiRosterTab({super.key, required this.store});

  @override
  State<AnchigiRosterTab> createState() => _AnchigiRosterTabState();
}

class _AnchigiRosterTabState extends State<AnchigiRosterTab> {
  final _nameCtl = TextEditingController();
  final _pasteCtl = TextEditingController();

  /// 추가 폼에서 고르는 중인 포지션(아직 명단에 없는 상태).
  final Map<String, String> _newTier = {};

  AnchigiStore get s => widget.store;

  @override
  void dispose() {
    _nameCtl.dispose();
    _pasteCtl.dispose();
    super.dispose();
  }

  /// 추가 폼 칩 순환 — 명단의 규칙과 동일하게 맞춘다.
  void _cycleNew(String pos) {
    setState(() {
      final t = _newTier[pos];
      if (t == null) {
        _newTier[pos] = _newTier.values.contains('main') ? 'sub' : 'main';
      } else if (t == 'main') {
        _newTier.remove(pos);
        final rest = s.seats.where(_newTier.containsKey).toList();
        if (rest.isNotEmpty) _newTier[rest.first] = 'main';
      } else if (t == 'sub') {
        _newTier[pos] = 'want';
      } else {
        _newTier.remove(pos);
      }
    });
  }

  Future<void> _add() async {
    final name = _nameCtl.text.trim();
    if (name.isEmpty) return;
    if (s.hasName(name)) {
      final ok = await _confirm(t('ag_dup_name'));
      if (!ok) return;
    }
    s.addPlayer(name, _newTier);
    setState(() {
      _nameCtl.clear();
      _newTier.clear();
    });
  }

  Future<bool> _confirm(String msg) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: NurungjiColors.light,
        content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w600)),
        actions: dialogButtons([
          DialogBtn.ghost(
            t('cancel'),
            onPressed: () => Navigator.pop(ctx, false),
          ),
          DialogBtn.primary(
            t('confirm'),
            onPressed: () => Navigator.pop(ctx, true),
          ),
        ]),
      ),
    );
    return r ?? false;
  }

  Future<void> _rename(AnchigiPlayer p) async {
    final v = await showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        title: t('ag_rename_title'),
        hint: t('ag_name_ph'),
        value: p.name,
      ),
    );
    if (v == null || v.trim().isEmpty) return;
    s.renamePlayer(p.id, v);
  }

  Future<void> _pickTime(
    String? cur,
    int fallbackHour,
    String title,
    ValueChanged<String> onSet,
  ) async {
    final m = parseTime(cur) ?? fallbackHour * 60;
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: m ~/ 60, minute: m % 60),
      helpText: title,
    );
    if (picked != null) onSet(formatTime(picked.hour * 60 + picked.minute));
  }

  @override
  Widget build(BuildContext context) {
    final present = s.present.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 40),
      children: [
        AgCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    t('ag_roster'),
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      color: NurungjiColors.dark,
                    ),
                  ),
                  const Spacer(),
                  AgStatChip(
                    label: t('ag_attend'),
                    value: '$present / ${s.players.length}',
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (s.players.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    t('ag_roster_empty'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: NurungjiColors.brown,
                    ),
                  ),
                )
              else
                for (final p in s.players) _playerRow(p),
              const SizedBox(height: 4),
              Text(
                t('ag_tier_hint'),
                style: const TextStyle(
                  fontSize: 11,
                  height: 1.5,
                  fontWeight: FontWeight.w600,
                  color: NurungjiColors.brown,
                ),
              ),
            ],
          ),
        ),
        _addCard(context),
        _pasteCard(),
        _bulkCard(),
      ],
    );
  }

  Widget _playerRow(AnchigiPlayer p) {
    final hl = s.picked == p.id;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(8, 8, 4, 8),
      decoration: BoxDecoration(
        color: hl ? NurungjiColors.yellow.withValues(alpha: .28) : Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: hl ? NurungjiColors.yellow : const Color(0x18000000),
        ),
      ),
      child: Column(
        children: [
          Row(
            children: [
              // 참석 토글.
              SizedBox(
                width: 34,
                child: Checkbox(
                  value: p.here,
                  activeColor: NurungjiColors.yellow,
                  checkColor: NurungjiColors.dark,
                  visualDensity: VisualDensity.compact,
                  onChanged: (v) => s.setHere(p.id, v ?? false),
                ),
              ),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: GestureDetector(
                        onTap: () => s.pick(p.id),
                        child: Text(
                          p.name,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: p.here
                                ? NurungjiColors.dark
                                : NurungjiColors.brown,
                          ),
                        ),
                      ),
                    ),
                    // ✎ 이름 바꾸기 — 기록은 id 로 묶여 있어 그대로 이어진다.
                    IconButton(
                      onPressed: () => _rename(p),
                      visualDensity: VisualDensity.compact,
                      iconSize: 15,
                      color: NurungjiColors.brown,
                      tooltip: t('ag_rename_title'),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                  ],
                ),
              ),
              // 퇴장 시간.
              TextButton(
                onPressed: () => _pickTime(
                  p.leave,
                  17,
                  t('ag_leave_title'),
                  (v) => s.setLeave(p.id, v),
                ),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 32),
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  foregroundColor: p.leave == null
                      ? NurungjiColors.brown
                      : NurungjiColors.urgent,
                ),
                child: Text(
                  p.leave == null
                      ? t('ag_leave_none')
                      : tf('ag_leave_at', {'t': p.leave!}),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (p.leave != null)
                IconButton(
                  onPressed: () => s.setLeave(p.id, null),
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  color: NurungjiColors.brown,
                  tooltip: t('ag_leave_clear'),
                  icon: const Icon(Icons.close),
                ),
              IconButton(
                onPressed: () async {
                  if (await _confirm(tf('ag_del_confirm', {'name': p.name}))) {
                    s.removePlayer(p.id);
                  }
                },
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                color: NurungjiColors.brown,
                tooltip: t('delete'),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
          const SizedBox(height: 2),
          // 9인제는 자리가 아홉 개라 한 줄에 다 안 들어간다 — 접어서 보여준다.
          Wrap(
            spacing: 5,
            runSpacing: 5,
            children: [
              for (final pos in s.seats)
                SizedBox(width: _chipWidth(context), child: _tierChip(p, pos)),
              if (p.isFlex)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: NurungjiColors.chipBg,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: const Color(0x22000000)),
                  ),
                  child: Text(
                    t('ag_flex_badge'),
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: NurungjiColors.brown,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // 📌 — 진행하는 사람이 자리를 직접 지정한다(실력 등급이 아니다).
              GestureDetector(
                onTap: p.isFlex ? null : () => s.togglePin(p.id),
                child: Opacity(
                  opacity: p.isFlex ? .35 : 1,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.pinned != null
                          ? NurungjiColors.yellow
                          : NurungjiColors.chipBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: const Color(0x18000000)),
                    ),
                    child: Text(
                      p.pinned != null
                          ? '📌 ${t('ag_posx_${p.pinned}')}'
                          : '📌',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: NurungjiColors.dark,
                      ),
                    ),
                  ),
                ),
              ),
              _pinTeamPicker(p),
              // ☕ 라운드마다 첫 경기는 쉬기(담타 등) — 되도록 첫 경기 대기로 둔다.
              Tooltip(
                message: t('ag_rest_first_hint'),
                child: GestureDetector(
                  onTap: () => s.toggleRestFirst(p.id),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: p.restFirst
                          ? NurungjiColors.yellow
                          : NurungjiColors.chipBg,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: const Color(0x18000000)),
                    ),
                    child: Text(
                      p.restFirst ? '☕ ${t('ag_rest_first')}' : '☕',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: NurungjiColors.dark,
                      ),
                    ),
                  ),
                ),
              ),
              // 늦게 오는 사람의 도착 시각 — 그 뒤에 시작하는 경기부터 들어간다.
              _tagButton(
                p.come == null
                    ? t('ag_come_none')
                    : tf('ag_come_at', {'t': p.come!}),
                on: p.come != null,
                onTap: () => _pickTime(
                  p.come,
                  15,
                  t('ag_come_title'),
                  (v) => s.setCome(p.id, v),
                ),
              ),
              if (p.come != null)
                IconButton(
                  onPressed: () => s.setCome(p.id, null),
                  visualDensity: VisualDensity.compact,
                  iconSize: 16,
                  color: NurungjiColors.brown,
                  tooltip: t('ag_come_clear'),
                  icon: const Icon(Icons.close),
                ),
              // 성별(남자겜 · 여자겜)
              if (s.useTags) ...[
                _tagButton(
                  p.gender == null ? t('ag_g_none') : t('ag_g_${p.gender}'),
                  on: p.gender != null,
                  onTap: () => s.cycleGender(p.id),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget _tagButton(
    String label, {
    required bool on,
    required VoidCallback onTap,
  }) => Semantics(
    button: true,
    child: GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: on ? NurungjiColors.yellow : NurungjiColors.chipBg,
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: const Color(0x18000000)),
        ),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: on ? NurungjiColors.dark : NurungjiColors.brown,
          ),
        ),
      ),
    ),
  );

  /// 자리 칩 하나의 폭 — 6인제는 다섯 칸(자리 5), 9인제는 세 칸씩 두 줄(역할 6).
  double _chipWidth(BuildContext context) {
    final w = MediaQuery.of(context).size.width - 28 - 24;
    final per = s.sport == 'v9' ? 3 : 5;
    return (w - (per - 1) * 5) / per;
  }

  /// 팀 고정 — A · B · C 고정이면 코어, 자유 편성이면 A · B 팀. 자유 편성에는 C 가
  /// 없으니 C 로 지정해 둔 사람은 자동으로 보인다(모드를 되돌리면 살아난다).
  Widget _pinTeamPicker(AnchigiPlayer p) {
    final teams = s.mode == 'abc' ? 3 : 2;
    final pin = (p.pinTeam ?? teams) < teams ? p.pinTeam : null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: pin == null ? NurungjiColors.chipBg : NurungjiColors.yellow,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: const Color(0x18000000)),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<int?>(
          value: pin,
          isDense: true,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w800,
            color: NurungjiColors.dark,
            fontFamily: 'Pretendard',
          ),
          items: [
            DropdownMenuItem(value: null, child: Text(t('ag_pin_team_any'))),
            for (var i = 0; i < teams; i++)
              DropdownMenuItem(value: i, child: Text(kTeamName[i])),
          ],
          onChanged: (v) => s.setPinTeam(p.id, v),
        ),
      ),
    );
  }

  Widget _tierChip(AnchigiPlayer p, String pos) {
    // '어디든'인 사람은 아직 아무것도 안 고른 상태 — 칩을 눌러 고르기 시작한다.
    final tier = p.rawTier(pos);
    final st = agTierStyle(pos, tier);
    // 가능 · 도전 칩의 ☆ 를 누르면 주 자리로(웹과 같다). 길게 눌러도 된다.
    final canPromote = tier == 'sub' || tier == 'want';
    final promote = canPromote ? () => s.promoteTier(p.id, pos) : null;
    return GestureDetector(
      onTap: () => s.cycleTier(p.id, pos),
      onLongPress: promote,
      child: Semantics(
        button: true,
        label: '${t('ag_pos_$pos')} ${tier == null ? '' : t('ag_tier_$tier')}',
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            color: st.bg,
            border: st.border,
            borderRadius: BorderRadius.circular(9),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (tier == 'main')
                    Text('★ ', style: TextStyle(fontSize: 10, color: st.fg)),
                  Flexible(
                    child: Text(
                      t('ag_posx_$pos'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        color: st.fg,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      tier == null ? '·' : t('ag_tier_$tier'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: st.fg.withValues(alpha: .8),
                      ),
                    ),
                  ),
                  if (canPromote)
                    Semantics(
                      button: true,
                      label: t('ag_make_main'),
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        onTap: promote,
                        child: Padding(
                          padding: const EdgeInsets.only(left: 3, right: 2),
                          child: Text(
                            '☆',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1,
                              fontWeight: FontWeight.w900,
                              color: st.fg,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _addCard(BuildContext context) => AgCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('ag_add_person'),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: NurungjiColors.dark,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _nameCtl,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _add(),
                decoration: InputDecoration(
                  hintText: t('ag_name_ph'),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton(
              onPressed: _add,
              style: ElevatedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 18,
                  vertical: 13,
                ),
              ),
              child: Text(t('ag_add_btn')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 5,
          runSpacing: 5,
          children: [
            for (final pos in s.seats)
              SizedBox(width: _chipWidth(context), child: _newChip(pos)),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          t('ag_add_hint'),
          style: const TextStyle(
            fontSize: 11,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: NurungjiColors.brown,
          ),
        ),
      ],
    ),
  );

  Widget _newChip(String pos) {
    final tier = _newTier[pos];
    final st = agTierStyle(pos, tier);
    return GestureDetector(
      onTap: () => _cycleNew(pos),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 5),
        decoration: BoxDecoration(
          color: st.bg,
          border: st.border,
          borderRadius: BorderRadius.circular(9),
        ),
        child: Column(
          children: [
            Text(
              t('ag_posx_$pos'),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: st.fg,
              ),
            ),
            Text(
              tier == null ? '·' : t('ag_tier_$tier'),
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: st.fg.withValues(alpha: .8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// 단톡방 참석 명단을 그대로 붙여넣는 길. 자리는 안 골라도 된다('어디든').
  Widget _pasteCard() => AgCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('ag_bulk_add'),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: NurungjiColors.dark,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _pasteCtl,
          minLines: 3,
          maxLines: 6,
          decoration: InputDecoration(
            hintText: t('ag_bulk_ph'),
            isDense: true,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            OutlinedButton(
              onPressed: () {
                final n = s.addPlayers(_pasteCtl.text);
                if (n == 0) return;
                _pasteCtl.clear();
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(tf('ag_bulk_added', {'n': '$n'}))),
                );
              },
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
              ),
              child: Text(
                t('ag_bulk_btn'),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${t(s.useTags ? 'ag_bulk_hint' : 'ag_bulk_hint_pos')}\n${t('ag_flex_player_hint')}\n${t('ag_pin_hint')}\n${t('ag_come_hint')}',
          style: const TextStyle(
            fontSize: 11,
            height: 1.5,
            fontWeight: FontWeight.w600,
            color: NurungjiColors.brown,
          ),
        ),
      ],
    ),
  );

  Widget _bulkCard() => AgCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          t('ag_bulk'),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 15,
            color: NurungjiColors.dark,
          ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => s.setAllHere(true),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: Text(
                  t('ag_all_on'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => s.setAllHere(false),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                ),
                child: Text(
                  t('ag_all_off'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () async {
                  if (await _confirm(t('ag_clear_confirm'))) s.clearRoster();
                },
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  foregroundColor: NurungjiColors.urgent,
                  side: const BorderSide(color: NurungjiColors.urgent),
                ),
                child: Text(
                  t('ag_to_default'),
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

/// 한 줄 적는 팝업(이름 바꾸기). 입력 칸 컨트롤러를 팝업이 닫힐 때(애니메이션 뒤) 정리하려고 따로 둔다.
class _TextDialog extends StatefulWidget {
  final String title;
  final String hint;
  final String value;

  const _TextDialog({
    required this.title,
    required this.hint,
    required this.value,
  });

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _ctl = TextEditingController(text: widget.value);

  @override
  void dispose() {
    _ctl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    backgroundColor: NurungjiColors.light,
    title: Text(
      widget.title,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w900),
    ),
    content: TextField(
      controller: _ctl,
      autofocus: true,
      maxLength: 20,
      textInputAction: TextInputAction.done,
      onSubmitted: (x) => Navigator.pop(context, x),
      decoration: InputDecoration(hintText: widget.hint, isDense: true),
    ),
    actions: dialogButtons([
      DialogBtn.ghost(t('cancel'), onPressed: () => Navigator.pop(context)),
      DialogBtn.primary(
        t('ag_day_save'),
        onPressed: () => Navigator.pop(context, _ctl.text),
      ),
    ]),
  );
}
