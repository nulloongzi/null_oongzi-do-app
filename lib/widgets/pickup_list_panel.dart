// pickup_list_panel.dart — 픽업 탭 목록 패널. 웹 renderPickupList 포팅.
// 이번주 배지·일정·종목/레벨/초보/English 칩·장소·게임비. 탭 → 상세.
import 'package:flutter/material.dart';
import '../models/pickup_spot.dart';
import '../services/i18n.dart';
import '../theme.dart';
import 'empty_mark.dart';
import 'pickup_chip.dart';

class PickupListPanel extends StatelessWidget {
  final List<PickupSpot> spots; // englishOnly 등 이미 필터된 목록
  final void Function(PickupSpot) onTap;
  final void Function(PickupSpot)? onInstaTap; // 인스타 핸들 탭(상세 열지 않고 바로 이동)
  const PickupListPanel({
    super.key,
    required this.spots,
    required this.onTap,
    this.onInstaTap,
  });

  String _sport(String? s) => s == '6s'
      ? t('sport_6s')
      : (s == '9s' ? t('sport_9s') : t('sport_mixed'));
  String _level(String? l) => pickupLevelLabel(l);

  @override
  Widget build(BuildContext context) {
    if (spots.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const EmptyMark(),
              const SizedBox(height: 12),
              Text(
                t('pk_empty'),
                textAlign: TextAlign.center,
                style: const TextStyle(color: NurungjiColors.brown),
              ),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 16),
      itemCount: spots.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (_, i) => _item(spots[i]),
    );
  }

  Widget _item(PickupSpot s) {
    final sched = (s.schedule != null && s.schedule!.isNotEmpty)
        ? s.schedule
        : s.scheduleText;
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: NurungjiColors.chipBg),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => onTap(s),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 이번주 공지가 있으면 그걸, 없으면 보통 일정(웹 .pl-when)
              for (final (i, line) in [
                if ((s.thisWeek ?? '').isNotEmpty)
                  '🔥 ${t('this_week')} · ${s.thisWeek!}',
                if ((sched ?? '').isNotEmpty) '🗓 ${i18nSchedule(sched)}',
              ].indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    line,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w800,
                      color: i == 0 && (s.thisWeek ?? '').isNotEmpty
                          ? NurungjiColors.urgentInk
                          : NurungjiColors.brown,
                    ),
                  ),
                ),
              Text(
                s.title,
                style: const TextStyle(
                  fontSize: 15,
                  height: 1.3,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF222222),
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 5,
                runSpacing: 5,
                children: [
                  PickupChip.sport(_sport(s.sport)),
                  PickupChip(_level(s.level)),
                  if (s.beginnerFriendly) PickupChip.beginner(t('beginner_ok')),
                  if (s.englishOk) PickupChip.english(t('english_ok')),
                ],
              ),
              if (s.venueName != null && s.venueName!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '📍 ${s.venueName}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF8A8079),
                    ),
                  ),
                )
              // 장소가 유동적인 크루: 체육관 대신 지역만 보여준다.
              else if (s.region != null && s.region!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '📍 ${i18nRegion(s.region!)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF8A8079),
                    ),
                  ),
                ),
              // 인스타 핸들 — 외국인에게 건네는 주 연락처라 목록에서 바로 보이게 한다.
              if (s.insta != null && s.insta!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: GestureDetector(
                    onTap: () => onInstaTap?.call(s),
                    child: Text(
                      '📷 @${s.insta}',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF1565C0),
                      ),
                    ),
                  ),
                ),
              if (s.feeInfo != null && s.feeInfo!.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    '💰 ${i18nPrice(s.feeInfo)}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF8A8079),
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
