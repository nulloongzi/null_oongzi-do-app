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

  /// 늦게 오거나 먼저 가는 사람의 시각. 시계 하나로 둘 다 정하고, 정하면 '15:00~' ·
  /// '~17:00' 처럼 있는 시간만 보인다.
  Widget _timeButton(AnchigiPlayer p) {
    final set = p.come != null || p.leave != null;
    return Tooltip(
      message: t('ag_time_title'),
      child: TextButton(
        onPressed: () => _editTimes(p),
        style: TextButton.styleFrom(
          minimumSize: const Size(40, 36),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          foregroundColor: set ? NurungjiColors.urgent : NurungjiColors.brown,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.schedule, size: 18),
            if (set) ...[
              const SizedBox(width: 4),
              Text(
                '${p.come ?? ''}~${p.leave ?? ''}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _editTimes(AnchigiPlayer p) => showDialog<void>(
    context: context,
    builder: (dialog) => ListenableBuilder(
      listenable: s,
      builder: (_, _) => AlertDialog(
        title: Text(p.name),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _timeRow(
              t('ag_come_title'),
              p.come,
              t('ag_come_clear'),
              15,
              (v) => s.setCome(p.id, v),
            ),
            const SizedBox(height: 8),
            _timeRow(
              t('ag_leave_title'),
              p.leave,
              t('ag_leave_clear'),
              17,
              (v) => s.setLeave(p.id, v),
            ),
          ],
        ),
        actions: dialogButtons([
          DialogBtn.primary(
            t('ag_time_done'),
            onPressed: () => Navigator.pop(dialog),
          ),
        ]),
      ),
    ),
  );

  /// 도착 · 퇴장 한 줄. 안 정했으면 [none](처음부터 · 끝까지)이 보인다.
  Widget _timeRow(
    String title,
    String? value,
    String none,
    int fallbackHour,
    ValueChanged<String?> onSet,
  ) => Row(
    children: [
      Expanded(
        child: Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: NurungjiColors.dark,
          ),
        ),
      ),
      TextButton(
        onPressed: () => _pickTime(value, fallbackHour, title, onSet),
        style: TextButton.styleFrom(
          backgroundColor: value == null
              ? NurungjiColors.chipBg
              : NurungjiColors.yellow,
          foregroundColor: value == null
              ? NurungjiColors.chipFg
              : NurungjiColors.dark,
          minimumSize: const Size(84, 40),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          value ?? none,
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800),
        ),
      ),
      // 지우는 자리는 늘 비워 둔다 — 시각을 정해도 칸이 옆으로 밀리지 않게.
      SizedBox(
        width: 40,
        child: value == null
            ? null
            : IconButton(
                onPressed: () => onSet(null),
                iconSize: 18,
                color: NurungjiColors.brown,
                tooltip: none,
                icon: const Icon(Icons.close),
              ),
      ),
    ],
  );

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
                Column(
                  children: [
                    for (final (i, p) in s.players.indexed) _playerRow(i, p),
                  ],
                ),
              const SizedBox(height: 8),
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

  /// 한 사람 한 줄 반: 참석 · 이름 · 정해 둔 것 · 시계 · 더보기, 그 아래 자리 칩.
  Widget _playerRow(int i, AnchigiPlayer p) {
    final team = _pinTeamOf(p);
    return Container(
      padding: const EdgeInsets.fromLTRB(0, 4, 0, 9),
      decoration: BoxDecoration(
        color: s.picked == p.id ? kAgPicked : null,
        border: i == 0 ? null : const Border(top: BorderSide(color: kAgHair)),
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
                    // 더보기에서 정해 둔 것만 작게 보인다.
                    if (p.pinned != null) _flag('📌', t('ag_pin_off_title')),
                    if (team != null)
                      _flag(kTeamName[team], t('ag_team_pick'), tag: true),
                    if (p.restFirst) _flag('☕', t('ag_rest_first')),
                    if (s.useTags && p.gender != null)
                      _flag(t('ag_g_${p.gender}'), t('ag_g_none')),
                    if (p.isFlex) _flag(t('ag_flex_badge'), ''),
                  ],
                ),
              ),
              _timeButton(p),
              IconButton(
                onPressed: () => _more(p),
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                color: NurungjiColors.brown,
                tooltip: t('ag_more'),
                icon: const Icon(Icons.more_vert),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7),
            child: Row(
              children: [
                for (final (k, pos) in s.seats.indexed) ...[
                  if (k > 0) const SizedBox(width: 5),
                  Expanded(child: _tierChip(p, pos)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// 이름 옆 작은 표시.
  /// 켜 둔 것 하나. [tag]는 그림이 아닌 글자(팀 A)를 이름과 구분하려고 이름표로.
  Widget _flag(String text, String meaning, {bool tag = false}) => Container(
    margin: const EdgeInsets.only(left: 5),
    padding: tag
        ? const EdgeInsets.symmetric(horizontal: 6, vertical: 1)
        : null,
    decoration: tag
        ? BoxDecoration(
            color: NurungjiColors.dark,
            borderRadius: BorderRadius.circular(6),
          )
        : null,
    child: Text(
      text,
      semanticsLabel: meaning.isEmpty ? null : '$meaning $text',
      style: TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w800,
        color: tag ? Colors.white : NurungjiColors.brown,
      ),
    ),
  );

  /// 자주 안 만지는 것 — 자리 고정 · 팀 · 첫 경기 쉬기 · 성별 · 이름 · 지우기.
  Future<void> _more(AnchigiPlayer p) => showDialog<void>(
    context: context,
    builder: (dialog) => ListenableBuilder(
      listenable: s,
      builder: (_, _) => AlertDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 12, 8, 0),
        contentPadding: const EdgeInsets.fromLTRB(20, 4, 12, 14),
        title: Row(
          children: [
            Expanded(child: Text(p.name, overflow: TextOverflow.ellipsis)),
            IconButton(
              onPressed: () => _rename(p),
              color: NurungjiColors.brown,
              tooltip: t('ag_rename_title'),
              icon: const Icon(Icons.edit_outlined, size: 20),
            ),
            IconButton(
              onPressed: () async {
                if (!await _confirm(tf('ag_del_confirm', {'name': p.name}))) {
                  return;
                }
                s.removePlayer(p.id);
                if (dialog.mounted) Navigator.pop(dialog);
              },
              color: NurungjiColors.brown,
              tooltip: t('delete'),
              icon: const Icon(Icons.delete_outline, size: 20),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // 진행하는 사람이 자리를 직접 지정한다(실력 등급이 아니다).
            _moreRow(
              '📌 ${t('ag_pin_off_title')}',
              Switch(
                value: p.pinned != null,
                onChanged: p.isFlex ? null : (_) => s.togglePin(p.id),
              ),
            ),
            // 라운드마다 첫 경기는 쉬기(담타 등) — 되도록 첫 경기 대기로 둔다.
            _moreRow(
              '☕ ${t('ag_rest_first')}',
              Switch(
                value: p.restFirst,
                onChanged: (_) => s.toggleRestFirst(p.id),
              ),
            ),
            _moreRow(t('ag_team_pick'), _pinTeamPicker(p)),
            // 성별(남자겜 · 여자겜)
            if (s.useTags)
              _moreRow(
                t('ag_g_none'),
                _tagButton(
                  p.gender == null ? '–' : t('ag_g_${p.gender}'),
                  on: p.gender != null,
                  onTap: () => s.cycleGender(p.id),
                ),
              ),
          ],
        ),
      ),
    ),
  );

  Widget _moreRow(String label, Widget control) => SizedBox(
    height: 48,
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: NurungjiColors.dark,
            ),
          ),
        ),
        control,
      ],
    ),
  );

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
  int? _pinTeamOf(AnchigiPlayer p) =>
      (p.pinTeam ?? 9) < (s.mode == 'abc' ? 3 : 2) ? p.pinTeam : null;

  Widget _pinTeamPicker(AnchigiPlayer p) {
    final teams = s.mode == 'abc' ? 3 : 2;
    final pin = _pinTeamOf(p);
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
    // 채움 = 주, 테두리 = 가능, 흐린 테두리 = 도전, 회색 = 안 섬. 길게 누르면 주 자리로.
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
          child: Text(
            t('ag_posx_$pos'),
            maxLines: 1,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: st.fg,
            ),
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
        child: Text(
          t('ag_posx_$pos'),
          maxLines: 1,
          textAlign: TextAlign.center,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: st.fg,
          ),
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
          t(s.useTags ? 'ag_bulk_hint' : 'ag_bulk_hint_pos'),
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
