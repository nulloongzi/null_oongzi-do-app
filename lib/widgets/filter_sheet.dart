// filter_sheet.dart — 동호회 필터 탑시트(위에서 내려옴) (급구·모집 토글 / 지역/요일/대상 + 검색). 웹 filterSheet 포팅.
// 적용 시 ClubFilter 반환(null=취소). 검색어도 함께 담아 반환.
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../screens/support_sheet.dart';
import '../services/club_filter.dart';
import '../services/i18n.dart';
import '../theme.dart';
import 'app_sheet.dart' show showTopSheet;
import 'chip_select.dart';

Future<ClubFilter?> showFilterSheet(BuildContext context, ClubFilter current) {
  // 검색바 옆 버튼에서 여는 시트라 위에서 내려온다(웹과 같음, docs/motion-spec.md §5)
  return showTopSheet<ClubFilter>(
    context,
    child: _FilterSheet(initial: current),
  );
}

class _FilterSheet extends StatefulWidget {
  final ClubFilter initial;
  const _FilterSheet({required this.initial});

  @override
  State<_FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<_FilterSheet> {
  late final Set<String> _regions = {...widget.initial.regions};
  late final Set<String> _days = {...widget.initial.days};
  late final Set<String> _targets = {...widget.initial.targets};
  // 급구만·모집 중 토글 — 칩 묶음으로 그리려고 Set 으로 든다.
  late final Set<String> _flags = {
    if (widget.initial.urgentOnly) 'urgent',
    if (widget.initial.recruitingOnly) 'recruiting',
  };
  late final TextEditingController _kw = TextEditingController(
    text: widget.initial.keyword,
  );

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
  void dispose() {
    _kw.dispose();
    super.dispose();
  }

  void _reset() {
    setState(() {
      _regions.clear();
      _days.clear();
      _targets.clear();
      _flags.clear();
      _kw.clear();
    });
  }

  void _apply() {
    Navigator.pop(
      context,
      ClubFilter(
        regions: _regions,
        days: _days,
        targets: _targets,
        keyword: _kw.text.trim(),
        urgentOnly: _flags.contains('urgent'),
        recruitingOnly: _flags.contains('recruiting'),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      // 탑시트가 키보드 위까지만 커지므로(app_sheet.dart) 아래 여백만 둔다
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t('filter_title'),
                    style: const TextStyle(
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      color: NurungjiColors.dark,
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _kw,
                    decoration: InputDecoration(
                      hintText: t('filter_search_hint'),
                      prefixIcon: const Icon(Icons.search),
                    ),
                  ),
                  // 🔥 급구만 · 🙋 모집 중 — 라벨이 스스로 설명하므로 묶음 제목 없이
                  Padding(
                    padding: const EdgeInsets.only(top: 14),
                    child: MultiChoiceChips(
                      options: [
                        (label: t('ug_filter'), value: 'urgent'),
                        (label: t('rc_filter'), value: 'recruiting'),
                      ],
                      selected: _flags,
                      onChanged: (s) => setState(() {
                        _flags
                          ..clear()
                          ..addAll(s);
                      }),
                    ),
                  ),
                  _section(
                    t('filter_region'),
                    _opts(ClubFilter.regionOptions, i18nRegion),
                    _regions,
                  ),
                  _section(
                    t('filter_day'),
                    _opts(ClubFilter.dayOptions, i18nDay),
                    _days,
                  ),
                  _section(t('filter_target'), _targetOpts(), _targets),
                  if (!isKo) _enHint(),
                  const SizedBox(height: 10),
                  _footer(),
                ],
              ),
            ),
          ),
          // 적용 줄은 내용이 길어도 늘 보이게 스크롤 밖에 둔다(웹 .fs-footer)
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton(onPressed: _reset, child: Text(t('filter_reset'))),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton(
                  onPressed: _apply,
                  child: Text(t('filter_apply')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // 정책·고객센터 링크 — 웹 필터 시트 맨 아래 줄과 같은 자리.
  Widget _footer() {
    Widget link(String key, VoidCallback onTap) => TextButton(
      onPressed: onTap,
      style: TextButton.styleFrom(
        foregroundColor: NurungjiColors.brown,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        textStyle: const TextStyle(fontFamily: 'Pretendard', fontSize: 12.5),
      ),
      child: Text(t(key)),
    );
    void page(String name) => launchUrl(
      Uri.parse('https://do.nulloongzi.com/$name'),
      mode: LaunchMode.externalApplication,
    );
    return Wrap(
      children: [
        link('sp_title', () => showSupportSheet(context)),
        link('policy_terms', () => page('terms.html')),
        link('policy_guidelines', () => page('guidelines.html')),
        link('policy_privacy', () => page('privacy.html')),
      ],
    );
  }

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
  ) {
    return Padding(
      padding: const EdgeInsets.only(top: 18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: NurungjiColors.dark,
            ),
          ),
          const SizedBox(height: 8),
          MultiChoiceChips(
            options: options,
            selected: selected,
            onChanged: (s) => setState(() {
              selected
                ..clear()
                ..addAll(s);
            }),
          ),
        ],
      ),
    );
  }
}
