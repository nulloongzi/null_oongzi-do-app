// report_dialog.dart — 신고·문의 창 (웹 js/data-trust.js 의 openReportModal · openInquiry 포팅).
//
// 둘 다 reports 컬렉션에 쓴다 — 운영자는 처리함 하나만 보면 된다. 보낸 글은 접수증을 남겨
// 고객센터(support_sheet.dart)에서 답글을 볼 수 있고, 답 푸시를 켤지 그 자리에서 묻는다.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LengthLimitingTextInputFormatter;

import '../screens/support_sheet.dart';
import '../services/analytics.dart';
import '../services/data_repository.dart';
import '../services/i18n.dart';
import '../services/support_service.dart';
import '../theme.dart';
import 'chip_select.dart';
import 'dialog_buttons.dart';
import 'form_parts.dart';

/// 사유 값은 firestore.rules 의 enum 과 정확히 같아야 한다(다르면 규칙에서 거부).
const List<String> kReportReasons = [
  'wrong_info',
  'closed',
  'duplicate',
  'inappropriate',
  'other',
];

/// 답장받을 메일 — firestore.rules 의 contact 검사와 같은 모양.
bool isValidContact(String v) =>
    v.length <= 120 && RegExp(r'^[^@\s]+@[^@\s]+[.][^@\s]+$').hasMatch(v);

/// 신고 창. [reason]·[detail]은 미리 채울 값(픽업 크루 내림 요청). 보냈으면 true.
Future<bool> openReportDialog(
  BuildContext context, {
  required String kind, // 'club' | 'pickup' | 'inquiry'
  required String targetId,
  required String targetName,
  String reason = '',
  String detail = '',
  DataRepository? repo,
  SupportService? support,
}) async {
  Track.event('report_open', {'kind': kind, 'id': targetId});
  final messenger = ScaffoldMessenger.of(context);
  final navigator = Navigator.of(context, rootNavigator: true);
  final service = support ?? SupportService();
  final id = await showDialog<String>(
    context: context,
    builder: (_) => _ReportDialog(
      kind: kind,
      targetId: targetId,
      targetName: targetName,
      reason: reason,
      detail: detail,
      repo: repo ?? DataRepository(),
      support: service,
    ),
  );
  if (id == null || !navigator.mounted) return id != null;

  final yes = await showDialog<bool>(
    context: navigator.context,
    builder: (ctx) => AlertDialog(
      title: Text(t('sp_push_ask')),
      content: Text(t(kind == 'inquiry' ? 'iq_done' : 'rp_done_support')),
      actions: dialogButtons([
        DialogBtn.ghost(
          t('sp_push_later'),
          onPressed: () => Navigator.pop(ctx, false),
        ),
        DialogBtn.primary(
          t('sp_push_btn'),
          onPressed: () => Navigator.pop(ctx, true),
        ),
      ]),
    ),
  );
  if (yes == true) {
    final r = await service.enablePush(id);
    if (messenger.mounted) {
      messenger.showSnackBar(SnackBar(content: Text(pushResultText(r))));
    }
  }
  return true;
}

/// 일반 문의 — 신고와 같은 창이지만 대상·사유가 없고 내용이 필수다.
Future<bool> openInquiryDialog(
  BuildContext context, {
  DataRepository? repo,
  SupportService? support,
}) => openReportDialog(
  context,
  kind: 'inquiry',
  targetId: 'inquiry',
  targetName: '',
  repo: repo,
  support: support,
);

class _ReportDialog extends StatefulWidget {
  const _ReportDialog({
    required this.kind,
    required this.targetId,
    required this.targetName,
    required this.reason,
    required this.detail,
    required this.repo,
    required this.support,
  });

  final String kind;
  final String targetId;
  final String targetName;
  final String reason;
  final String detail;
  final DataRepository repo;
  final SupportService support;

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  late final TextEditingController _detail = TextEditingController(
    text: widget.detail,
  );
  final TextEditingController _contact = TextEditingController();
  late String _reason = widget.reason;
  bool _sending = false;
  String? _error;

  bool get _inquiry => widget.kind == 'inquiry';

  @override
  void dispose() {
    _detail.dispose();
    _contact.dispose();
    super.dispose();
  }

  String? _problem(String detail, String contact) {
    if (_inquiry && detail.length < 2) return t('iq_need_detail');
    if (!_inquiry && _reason.isEmpty) return t('rp_need_reason');
    if (contact.isNotEmpty && !isValidContact(contact)) {
      return t('rp_contact_invalid');
    }
    return null;
  }

  Future<void> _submit() async {
    final detail = _detail.text.trim();
    final contact = _contact.text.trim();
    final problem = _problem(detail, contact);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      final sent = await widget.repo.createReport(
        kind: widget.kind,
        targetId: widget.targetId,
        targetName: widget.targetName,
        reason: _inquiry ? 'other' : _reason,
        detail: detail,
        contact: contact,
      );
      Track.event('report_submit', {
        'kind': widget.kind,
        'id': widget.targetId,
        'reason': _inquiry ? 'inquiry' : _reason,
      });
      // 글은 이미 갔다 — 접수증을 못 남겨도 다시 보내게 하지 않는다.
      try {
        await widget.support.addReceipt(
          sent.id,
          guestUid: sent.guest ? sent.uid : null,
        );
      } catch (e) {
        debugPrint('접수증 저장 실패: $e');
      }
      if (mounted) Navigator.pop(context, sent.id);
    } catch (e) {
      debugPrint('신고 전송 실패: $e');
      if (mounted) {
        setState(() {
          _sending = false;
          _error = t('rp_fail');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
    clipBehavior: Clip.antiAlias,
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: 420,
        maxHeight: MediaQuery.sizeOf(context).height * 0.85,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FormHeader(
            t(_inquiry ? 'iq_open' : 'rp_title'),
            padding: const EdgeInsets.fromLTRB(20, 10, 8, 10),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: _body(),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _body() => [
    if (!_inquiry)
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          widget.targetName,
          style: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w700,
            color: NurungjiColors.dark,
          ),
        ),
      ),
    Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: NurungjiColors.bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        t(_inquiry ? 'iq_intro' : 'rp_intro_contact'),
        style: formNoteStyle,
      ),
    ),
    if (!_inquiry)
      FormGroup(
        t('rp_reason_label'),
        SingleChoiceChips(
          dense: true,
          options: [
            for (final r in kReportReasons) (label: t('rp_$r'), value: r),
          ],
          selected: _reason,
          onChanged: (r) => setState(() {
            _reason = r;
            _error = null;
          }),
        ),
      ),
    FormGroup(
      t(_inquiry ? 'iq_detail_label' : 'rp_detail_label'),
      TextField(
        controller: _detail,
        maxLines: 3,
        // 글자 수 표시는 웹에 없다 — 500자에서 더 안 써질 뿐
        inputFormatters: [LengthLimitingTextInputFormatter(500)],
        decoration: InputDecoration(
          hintText: t(_inquiry ? 'iq_detail_ph' : 'rp_detail_ph'),
        ),
      ),
    ),
    FormGroup(
      t('rp_contact_label'),
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _contact,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            decoration: InputDecoration(hintText: t('rp_contact_ph')),
          ),
          const SizedBox(height: 6),
          Text(t('rp_contact_note'), style: formNoteStyle),
        ],
      ),
    ),
    if (_error != null)
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(_error!, style: fieldErrorStyle),
      ),
    const SizedBox(height: 6),
    ElevatedButton(
      onPressed: _sending ? null : _submit,
      style: formSubmitStyle,
      child: Text(
        _sending ? t('rp_sending') : t(_inquiry ? 'iq_submit' : 'rp_submit'),
      ),
    ),
    // 문의는 고객센터에서만 열리니 신고 창에만 둔다
    if (!_inquiry)
      TextButton(
        onPressed: () => showSupportSheet(context),
        style: TextButton.styleFrom(
          foregroundColor: NurungjiColors.brown,
          textStyle: const TextStyle(
            fontFamily: 'Pretendard',
            fontSize: 12,
            decoration: TextDecoration.underline,
          ),
        ),
        child: Text(t('sp_link')),
      ),
  ];
}
