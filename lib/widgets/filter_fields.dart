// filter_fields.dart — 검색 창(돋보기) 안에서 펼쳐지는 동호회 조건 칸. 웹 #filterFields · #filterFoot.
// 고르는 즉시 [onChanged] 로 알린다 — '적용하기'는 없다. 검색어 칸은 창 위쪽에 하나뿐이다.
import 'package:flutter/material.dart';
import '../services/club_filter.dart';
import '../services/i18n.dart';
import '../theme.dart';
import 'chip_select.dart';

class FilterFields extends StatelessWidget {
  final ClubFilter filter;
  final int count; // 지금 조건에 맞는 곳 수
  final ValueChanged<ClubFilter> onChanged;
  final VoidCallback onShow; // 'N곳 보기'
  const FilterFields({
    super.key,
    required this.filter,
    required this.count,
    required this.onChanged,
    required this.onShow,
  });

  // 값(KO)은 필터 매칭용으로 유지, 라벨만 표시 언어로 변환.
  static List<ChipOption> _opts(
    List<String> v,
    String Function(String) labelOf,
  ) => v.map((e) => (label: labelOf(e), value: e)).toList();

  // 대상: 영어모드면 6인제를 맨 앞 + '🏐 6s' 강조(외국인 축), 나머지는 i18nTarget.
  List<ChipOption> _targetOpts() {
    const base = ClubFilter.targetOptions;
    if (isKo) return base.map((e) => (label: e, value: e)).toList();
    final ordered = ['6인제', ...base.where((e) => e != '6인제')];
    return ordered
        .map((e) => (label: e == '6인제' ? '🏐 6s' : i18nTarget(e), value: e))
        .toList();
  }

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Flexible(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 라벨이 스스로 설명하므로 묶음 제목 없이
              MultiChoiceChips(
                options: [
                  (label: t('ug_filter'), value: 'urgent'),
                  (label: t('rc_filter'), value: 'recruiting'),
                ],
                selected: {
                  if (filter.urgentOnly) 'urgent',
                  if (filter.recruitingOnly) 'recruiting',
                },
                onChanged: (s) => onChanged(
                  filter.copyWith(
                    urgentOnly: s.contains('urgent'),
                    recruitingOnly: s.contains('recruiting'),
                  ),
                ),
              ),
              _section(
                t('region_label'),
                _opts(ClubFilter.regionOptions, i18nRegion),
                filter.regions,
                (s) => filter.copyWith(regions: s),
              ),
              _section(
                t('day_label'),
                _opts(ClubFilter.dayOptions, i18nDay),
                filter.days,
                (s) => filter.copyWith(days: s),
              ),
              _section(
                t('target_label'),
                _targetOpts(),
                filter.targets,
                (s) => filter.copyWith(targets: s),
              ),
              if (!isKo) _enHint(),
            ],
          ),
        ),
      ),
      // 조건이 길어도 늘 보이는 줄(웹 .fs-footer)
      Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: Color(0x268D6E63))),
        ),
        child: Row(
          children: [
            Expanded(
              flex: 3,
              child: _footerBtn(
                t('filter_reset'),
                () => onChanged(const ClubFilter()),
                bg: const Color(0x4DD7CCC8),
                fg: NurungjiColors.dark,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 7,
              child: Semantics(
                liveRegion: true,
                child: _footerBtn(
                  count > 0
                      ? tf('fs_show', {'n': '$count'})
                      : t('empty_result'),
                  onShow,
                  bg: NurungjiColors.dark,
                  fg: Colors.white,
                  shadow: true,
                ),
              ),
            ),
          ],
        ),
      ),
    ],
  );

  // 웹 .fs-btn-reset / .fs-btn-apply
  Widget _footerBtn(
    String label,
    VoidCallback onTap, {
    required Color bg,
    required Color fg,
    bool shadow = false,
  }) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(16),
      boxShadow: shadow
          ? const [
              BoxShadow(
                color: Color(0x4D4E342E),
                blurRadius: 16,
                offset: Offset(0, 6),
              ),
            ]
          : null,
    ),
    child: ElevatedButton(
      onPressed: onTap,
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        padding: const EdgeInsets.symmetric(vertical: 13),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: Text(label, maxLines: 1),
    ),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 15,
        fontWeight: FontWeight.w700,
        color: NurungjiColors.brown,
      ),
    ),
  );

  Widget _enHint() => Container(
    margin: const EdgeInsets.only(top: 12),
    padding: const EdgeInsets.all(12),
    decoration: const BoxDecoration(
      color: Color(0x1AFAC710),
      border: Border(left: BorderSide(color: NurungjiColors.yellow, width: 4)),
      borderRadius: BorderRadius.all(Radius.circular(8)),
    ),
    child: Text(
      t('fs_en_hint'),
      style: const TextStyle(
        fontSize: 13,
        height: 1.35,
        color: NurungjiColors.dark,
      ),
    ),
  );

  Widget _section(
    String label,
    List<ChipOption> options,
    Set<String> selected,
    ClubFilter Function(Set<String>) next,
  ) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        MultiChoiceChips(
          options: options,
          selected: selected,
          onChanged: (s) => onChanged(next({...s})),
        ),
      ],
    ),
  );
}
