// data_trust_row.dart — 최종 확인일 + 신고 통로 (웹 js/data-trust.js 포팅).
//
// guidelines.html 이 약속한 두 가지를 화면에서 잇는다:
//   · "6개월마다 점검, 30일 무응답 시 표시 중단" → 최종 확인일 + 오래되면 '확인 필요'
//   · "잘못된 정보 신고 시 영업일 7일 이내 확인"  → 상세에서 바로 보내는 인앱 신고
//
// 신고는 reports 컬렉션에 쓰고, Cloud Function(onReportCreated)이 운영자 카톡으로
// 알린다 — 인증 배지 심사와 같은 파이프. 메일 앱으로 나가지 않아 이탈이 없고,
// 이력이 남아 "며칠 만에 확인했나"를 셀 수 있다.
import 'package:flutter/material.dart';

import '../services/data_repository.dart';
import '../services/i18n.dart';
import '../services/support_service.dart';
import '../theme.dart';
import 'report_dialog.dart';

/// guidelines.html 2-3 의 점검 주기와 같은 값. 웹 STALE_MONTHS 와 맞춘다.
const int kStaleMonths = 6;

/// 오래된 항목인가? 관리자가 data_status 를 명시했으면 그 값이 우선한다.
bool isStaleData(DateTime? lastVerified, String? dataStatus, {DateTime? now}) {
  if (dataStatus == 'needs_check' || dataStatus == 'dormant') return true;
  if (lastVerified == null) return false; // 확인일을 모르면 낙인찍지 않는다
  final base = now ?? DateTime.now();
  final cutoff = DateTime(base.year, base.month - kStaleMonths, base.day);
  return lastVerified.isBefore(cutoff);
}

String _fmt(DateTime d) => '${d.year}.${d.month}.${d.day}';

class DataTrustRow extends StatelessWidget {
  const DataTrustRow({
    super.key,
    required this.kind, // 'club' | 'pickup'
    required this.targetId,
    required this.targetName,
    this.lastVerified,
    this.dataStatus,
    this.repo,
    this.support,
  });

  final String kind;
  final String targetId;
  final String targetName;
  final DateTime? lastVerified;
  final String? dataStatus;

  /// DI 시임 — 테스트에서 fake 주입. 기본값은 프로덕션 싱글턴.
  final DataRepository? repo;
  final SupportService? support;

  @override
  Widget build(BuildContext context) {
    final stale = isStaleData(lastVerified, dataStatus);
    final line = lastVerified == null
        ? '🕒 ${t('dt_unknown')}'
        : '${stale ? '⚠️ ' : '🕒 '}${t('dt_last_verified')} ${_fmt(lastVerified!)}'
              '${stale ? ' · ${t('dt_needs_check')}' : ''}';

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        padding: const EdgeInsets.only(top: 12),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0x0D000000))),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                line,
                style: TextStyle(
                  fontSize: 12,
                  color: stale ? const Color(0xFFB26A00) : Colors.grey,
                  fontWeight: stale ? FontWeight.bold : FontWeight.normal,
                ),
              ),
            ),
            const SizedBox(width: 8),
            GestureDetector(
              onTap: () => openReportDialog(
                context,
                kind: kind,
                targetId: targetId,
                targetName: targetName,
                repo: repo,
                support: support,
              ),
              child: Text(
                t('dt_report'),
                style: const TextStyle(
                  fontSize: 12,
                  color: NurungjiColors.brown,
                  decoration: TextDecoration.underline,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
