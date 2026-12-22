// guide_panel.dart — 사용설명서: 인스타 '사용법' 릴스 표지를 전자책 서재처럼 (웹 js/top-panels.js 포팅).
// 새 편을 올리면 웹과 여기에 한 줄, assets/guide 에 표지 한 장(300x400)을 더한다.
import 'package:flutter/material.dart';

import '../services/i18n.dart';
import '../theme.dart';
import 'bounce_tap.dart';

typedef Guide = ({int no, String ko, String en, String reel});

const List<Guide> kGuides = [
  (no: 1, ko: '지도에서 팀 찾기', en: 'Find a team', reel: 'DerLWYRyCb0'),
  (no: 2, ko: '팀을 도시락에 담기', en: 'Save teams', reel: 'DetcA22Roe4'),
  (no: 3, ko: '내 배구 명함 만들기', en: 'Make a name card', reel: 'DevZw0tSlCV'),
  (no: 4, ko: '우리 팀 직접 등록', en: 'Add your team', reel: 'DeyoczwyoU2'),
  (no: 5, ko: '인증 배지 달기', en: 'Get verified', reel: 'De1KlOUSRlp'),
  (no: 6, ko: '우리 팀 릴스 띄우기', en: 'Show your reels', reel: 'De38L47ypJk'),
  (no: 7, ko: '이번 주 뛸 곳', en: 'Play this week', reel: 'De68i-6yMFa'),
  (no: 8, ko: '팀 정보 고치기', en: 'Edit team info', reel: 'De87b1_y2N_'),
  (no: 9, ko: '게스트 급구 올리기', en: 'Find a sub fast', reel: 'De_gor9yRP8'),
  (no: 10, ko: '식구 모집하기', en: 'Recruit members', reel: 'DfCjDiFSmrw'),
  (no: 11, ko: '세부 위치 감추기', en: 'Hide exact spot', reel: 'DfE12yxyaTM'),
  (no: 12, ko: '픽업 게임 고르기', en: 'Pick a pickup', reel: 'DfMa5JeyC-q'),
  (no: 13, ko: '안치기 자리 짜기', en: 'Set positions', reel: 'DfPf_UGSgvB'),
  (no: 14, ko: '밥친구 맺기', en: 'Add friends', reel: 'DfTK_xKyFLg'),
  (no: 15, ko: '같이 뛰는 날 찾기', en: 'Match schedules', reel: 'DfWtJaGykHq'),
  (no: 16, ko: '꿀팁 3가지', en: '3 handy tips', reel: 'Dfj04ObyxJ9'),
];

const Map<String, List<int>> kGuideShelves = {
  'gd_start': [1, 2, 7, 12, 3, 16],
  'gd_together': [14, 15, 13],
  'gd_team': [4, 5, 8, 9, 10, 6, 11],
};

class GuidePanel extends StatelessWidget {
  final ValueChanged<Guide> onGuide;
  final VoidCallback onInsta;
  const GuidePanel({super.key, required this.onGuide, required this.onInsta});

  static const _head = TextStyle(
    fontSize: 15,
    fontWeight: FontWeight.w800,
    color: NurungjiColors.dark,
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(t('gd_title'), style: _head.copyWith(fontSize: 18)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
          child: Text(
            t('gd_sub'),
            style: const TextStyle(fontSize: 13, color: NurungjiColors.brown),
          ),
        ),
        for (final s in kGuideShelves.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text(t(s.key), style: _head),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final (i, no) in s.value.indexed) ...[
                  if (i > 0) const SizedBox(width: 12),
                  _book(context, kGuides[no - 1]),
                ],
              ],
            ),
          ),
        ],
        Center(
          child: TextButton(
            onPressed: onInsta,
            child: Text(
              '${t('gd_insta')} @null_oongzi_do',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: NurungjiColors.brown,
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Widget _book(BuildContext context, Guide g) {
    const radius = BorderRadius.horizontal(
      left: Radius.circular(5),
      right: Radius.circular(10),
    );
    return Semantics(
      link: true,
      child: BounceTap(
        key: ValueKey('guide_${g.no}'),
        scale: 0.95,
        onTap: () => onGuide(g),
        child: SizedBox(
          width: 104,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 104,
                height: 139,
                foregroundDecoration: const BoxDecoration(
                  borderRadius: radius,
                  // 책등
                  gradient: LinearGradient(
                    colors: [
                      Color(0x474E342E),
                      Color(0x0A4E342E),
                      Color(0x004E342E),
                    ],
                    stops: [0, 0.055, 0.077],
                  ),
                ),
                decoration: const BoxDecoration(
                  color: Color(0xFFFCF9F2),
                  borderRadius: radius,
                  boxShadow: [
                    BoxShadow(
                      color: Color(0x475D4037),
                      blurRadius: 12,
                      offset: Offset(0, 5),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: radius,
                  child: Image.asset(
                    'assets/guide/${'${g.no}'.padLeft(2, '0')}.webp',
                    fit: BoxFit.cover,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
              const SizedBox(height: 7),
              Text(
                isKo ? g.ko : g.en,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.2,
                  color: NurungjiColors.dark,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
