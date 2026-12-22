// support_sheet.dart — 고객센터: 내가 보낸 신고·문의의 상태와 답글 (웹 support.html · js/support.js 포팅).
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/data_repository.dart';
import '../services/i18n.dart';
import '../services/support_service.dart';
import '../theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/report_dialog.dart';
import '../widgets/dialog_buttons.dart';

/// [focusId]: 답글 푸시를 눌러 왔을 때 보여 줄 글.
Future<void> showSupportSheet(BuildContext context, {String? focusId}) =>
    showAppSheet<void>(context, child: SupportSheet(focusId: focusId));

/// 못 본 답이 있다고 알리는 팝업. 닫아도 본 것으로 남겨 다시 띄우지 않는다.
Future<void> showReplyNotice(
  BuildContext context,
  List<SupportTicket> fresh, {
  required SupportService service,
}) async {
  final open = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(t('sp_new_reply')),
      content: Text(t('sp_new_reply_body')),
      actions: dialogButtons([
        DialogBtn.ghost(
          t('sp_new_reply_close'),
          onPressed: () => Navigator.pop(ctx, false),
        ),
        DialogBtn.primary(
          t('sp_new_reply_open'),
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ]),
    ),
  );
  if (open == true && context.mounted) {
    await showSupportSheet(
      context,
      focusId: fresh.length == 1 ? fresh.first.id : null,
    );
    return;
  }
  try {
    await service.fetchMine(seen: true);
  } catch (e) {
    debugPrint('답글 확인 표시 실패: $e');
  }
}

class SupportSheet extends StatefulWidget {
  const SupportSheet({super.key, this.focusId, this.service, this.repo});

  final String? focusId;

  /// DI 시임 — 테스트에서 fake 주입.
  final SupportService? service;
  final DataRepository? repo;

  @override
  State<SupportSheet> createState() => _SupportSheetState();
}

class _SupportSheetState extends State<SupportSheet> {
  static const _resolutions = {
    'fixed': 'sp_res_fixed',
    'answered': 'sp_res_answered',
    'no_action': 'sp_res_no_action',
    'reels_hidden': 'sp_res_reels_hidden',
  };

  late final SupportService _service = widget.service ?? SupportService();
  late final DataRepository _repo = widget.repo ?? DataRepository();
  final _focusKey = GlobalKey();

  List<SupportTicket>? _items; // null: 아직 못 받음
  bool _failed = false;
  Set<String> _pushOn = {};
  String? _asking; // 푸시를 켜는 중인 글
  final Map<String, String> _pushMsg = {};

  @override
  void initState() {
    super.initState();
    _load(focus: true);
  }

  Future<void> _load({bool focus = false}) async {
    if (_failed) setState(() => _failed = false);
    try {
      final items = await _service.fetchMine(seen: true);
      final on = await _service.pushIds();
      if (!mounted) return;
      setState(() {
        _items = items;
        _pushOn = on;
      });
      if (focus) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final c = _focusKey.currentContext;
          if (c != null) Scrollable.ensureVisible(c, alignment: 0.3);
        });
      }
    } catch (e) {
      debugPrint('고객센터 불러오기 실패: $e');
      if (mounted) {
        setState(() {
          _items = null;
          _failed = true;
        });
      }
    }
  }

  Future<void> _inquire() async {
    if (await openInquiryDialog(context, repo: _repo, support: _service)) {
      if (mounted) await _load();
    }
  }

  Future<void> _askPush(String id) async {
    setState(() => _asking = id);
    final r = await _service.enablePush(id);
    if (!mounted) return;
    setState(() {
      _asking = null;
      if (r == PushResult.on) {
        _pushOn = {..._pushOn, id};
      } else {
        _pushMsg[id] = pushResultText(r);
      }
    });
    if (r == PushResult.closed) await _load();
  }

  static const _sub = TextStyle(fontSize: 13, color: NurungjiColors.brown);
  static const _text = TextStyle(
    fontSize: 15,
    height: 1.5,
    color: NurungjiColors.dark,
  );

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final guest = _repo.currentUid == null || _repo.isAnonymous;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SheetTitle(t('sp_title')),
            Text(t('sp_intro'), style: _sub),
            const SizedBox(height: 14),
            ElevatedButton(onPressed: _inquire, child: Text(t('iq_open'))),
            const SizedBox(height: 22),
            Text(
              t('sp_list'),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: NurungjiColors.dark,
              ),
            ),
            const SizedBox(height: 10),
            if (_failed) ...[
              Text(t('sp_error'), style: _text),
              const SizedBox(height: 8),
              OutlinedButton(onPressed: _load, child: Text(t('sp_retry'))),
            ] else if (items == null)
              Text(t('sp_loading'), style: _sub)
            else if (items.isEmpty)
              Text(t('sp_empty'), style: _sub)
            else
              for (final it in items) _ticket(it),
            if (items != null && items.any((it) => !it.open))
              Text(t('sp_again'), style: _sub),
            if (guest) ...[
              const SizedBox(height: 8),
              Text(t('sp_guest_note'), style: _sub),
            ],
            const SizedBox(height: 14),
            const Divider(height: 1, color: Color(0xFFEFE8DC)),
            _policies(),
          ],
        ),
      ),
    );
  }

  // 이용약관 · 운영 기준 · 개인정보처리방침(웹 .hp-policy 와 같은 자리)
  Widget _policies() => Wrap(
    alignment: WrapAlignment.center,
    children: [
      for (final (key, page) in const [
        ('policy_terms', 'terms.html'),
        ('policy_guidelines', 'guidelines.html'),
        ('policy_privacy', 'privacy.html'),
      ])
        TextButton(
          onPressed: () => launchUrl(
            Uri.parse('https://do.nulloongzi.com/$page'),
            mode: LaunchMode.externalApplication,
          ),
          style: TextButton.styleFrom(
            foregroundColor: NurungjiColors.brown,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle: const TextStyle(
              fontFamily: 'Pretendard',
              fontSize: 12.5,
            ),
          ),
          child: Text(t(key)),
        ),
    ],
  );

  String _date(DateTime? d) =>
      d == null ? '' : ' · ${d.year}.${d.month}.${d.day}';

  Widget _ticket(SupportTicket it) => Container(
    key: it.id == widget.focusId ? _focusKey : ValueKey(it.id),
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                t(it.isInquiry ? 'sp_kind_inquiry' : 'sp_kind_report') +
                    _date(it.at),
                style: _sub,
              ),
            ),
            _stateChip(it),
          ],
        ),
        if (it.targetName.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              it.targetName,
              style: _text.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        if (!it.isInquiry && kReportReasons.contains(it.reason))
          Text(t('rp_${it.reason}'), style: _sub),
        if (it.detail.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(it.detail, style: _text),
          ),
        const SizedBox(height: 10),
        if (it.open) ..._waiting(it.id) else _reply(it),
      ],
    ),
  );

  Widget _stateChip(SupportTicket it) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: it.open ? NurungjiColors.chipBg : NurungjiColors.yellow,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      t(
        it.open
            ? 'sp_st_open'
            : it.reply.isNotEmpty
            ? 'sp_st_replied'
            : 'sp_st_done',
      ),
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w700,
        color: NurungjiColors.dark,
      ),
    ),
  );

  List<Widget> _waiting(String id) => [
    Text(t('sp_open_note'), style: _sub),
    if (_pushOn.contains(id))
      Text(t('sp_push_on'), style: _sub)
    else ...[
      if (_pushMsg[id] != null) Text(_pushMsg[id]!, style: _sub),
      const SizedBox(height: 10),
      OutlinedButton(
        onPressed: _asking == null ? () => _askPush(id) : null,
        child: Text(t('sp_push_btn')),
      ),
    ],
  ];

  Widget _reply(SupportTicket it) => Container(
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: NurungjiColors.bg,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t('sp_reply') + _date(it.resolvedAt), style: _sub),
        const SizedBox(height: 4),
        Text(
          it.reply.isNotEmpty
              ? it.reply
              : t(_resolutions[it.resolution] ?? 'sp_res_done'),
          style: _text,
        ),
      ],
    ),
  );
}
