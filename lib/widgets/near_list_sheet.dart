// near_list_sheet.dart — 새 동네 알림을 눌렀을 때 알린 곳들의 목록(두 곳 이상일 때).
// 지도만 옮기면 평소 첫 화면과 구별이 안 되고, 픽업은 동호회 지도에 핀이 없어 알림 속 이름을 찾을 수 없다.
import 'package:flutter/material.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/i18n.dart';
import '../services/this_week.dart' show shortPlace;
import '../theme.dart';
import 'app_sheet.dart';

/// 고른 곳([Club] 또는 [PickupSpot]). 닫으면 null.
Future<Object?> showNearListSheet(BuildContext context, List<Object> places) =>
    showAppSheet<Object>(context, child: NearListSheet(places: places));

class NearListSheet extends StatelessWidget {
  const NearListSheet({super.key, required this.places});

  /// [Club]과 [PickupSpot]. 알림에 적힌 순서(가까운 순) 그대로 보여 준다.
  final List<Object> places;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(t('na_notice_title')),
          for (final p in places) _row(context, p),
        ],
      ),
    ),
  );

  Widget _row(BuildContext context, Object p) {
    final (id, name, schedule, place, pickup) = switch (p) {
      Club c => (c.id, c.name, c.schedule, shortPlace(c.address), false),
      PickupSpot s => (
        s.id,
        s.title,
        (s.schedule ?? '').isNotEmpty ? s.schedule : s.scheduleText,
        (s.venueName ?? '').isNotEmpty
            ? s.venueName!
            : i18nRegion(s.region ?? ''),
        true,
      ),
      _ => throw ArgumentError.value(p),
    };
    final sub = [
      if ((schedule ?? '').isNotEmpty) i18nSchedule(schedule),
      if (place.isNotEmpty) place,
    ].join(' · ');
    return InkWell(
      key: ValueKey('near_$id'),
      borderRadius: BorderRadius.circular(12),
      onTap: () => Navigator.of(context).pop(p),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Flexible(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: NurungjiColors.dark,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: pickup
                        ? const Color(0xFFE0F2F1)
                        : NurungjiColors.chipBg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    t(pickup ? 'pickup' : 'clubs'),
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: pickup
                          ? NurungjiColors.teal
                          : NurungjiColors.brown,
                    ),
                  ),
                ),
              ],
            ),
            if (sub.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 3),
                child: Text(
                  sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13,
                    color: NurungjiColors.brown,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
