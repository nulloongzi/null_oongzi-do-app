// share_menu.dart — 통합 공유 바텀시트. 웹 openShareMenu 포팅.
// 헤드라인=인스타 스토리, 그 외 피드·릴스 프레임 / 카톡 / 링크복사 / 다른앱(OS 공유시트).
import 'package:flutter/material.dart';
import 'package:kakao_flutter_sdk_share/kakao_flutter_sdk_share.dart' as kakao;
import '../services/analytics.dart';
import '../services/i18n.dart';
import '../services/share_service.dart';
import '../theme.dart';

void showShareMenu(
  BuildContext context, {
  required String url,
  required String shareTitle,
  VoidCallback? onStory, // 인스타 스토리 (스토리 카드 렌더 → IG)
  VoidCallback? onFeed, // 피드 이미지 3:4 (카드 렌더 → OS 공유시트)
  VoidCallback?
  onSticker, // 릴스 프레임 (9:16 투명 PNG → 갤러리 저장. 계측은 saveReelFrame 이 한다)
}) {
  final u = Uri.tryParse(url);
  final idP = <String, Object?>{
    if (u?.queryParameters['club'] != null)
      'club_id': u!.queryParameters['club'],
    if (u?.queryParameters['spot'] != null)
      'spot_id': u!.queryParameters['spot'],
  };
  showDialog(
    context: context,
    barrierColor: NurungjiColors.dim, // 따뜻한 갈색 딤 (웹 --dim)
    builder: (ctx) => Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 36, vertical: 24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NurungjiRadius.dialog),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 20, 18, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(
                t('share_title'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: NurungjiColors.dark,
                ),
              ),
            ),
            if (onStory != null)
              _menuButton(
                label: t('share_story'),
                hint: t('share_story_hint'),
                primary: true,
                onTap: () {
                  Navigator.pop(ctx);
                  Track.event('share', {'method': 'ig_story', ...idP});
                  onStory();
                },
              ),
            if (onFeed != null)
              _menuButton(
                label: t('share_feed'),
                onTap: () {
                  Navigator.pop(ctx);
                  Track.event('share', {'method': 'feed_card', ...idP});
                  onFeed();
                },
              ),
            if (onSticker != null)
              _menuButton(
                label: t('share_sticker'),
                onTap: () {
                  Navigator.pop(ctx);
                  onSticker();
                },
              ),
            _menuButton(
              label: t('share_kakao'),
              onTap: () async {
                Navigator.pop(ctx);
                Track.event('share', {'method': 'kakao', ...idP});
                // 리치카드(웹 Kakao.Share.sendDefault 대응): 제목+로고+보기 버튼.
                // 카톡 미설치/실패 시 OS 공유시트 폴백(웹 폴백 체인과 동일).
                var sent = false;
                try {
                  if (await kakao.ShareClient.instance
                      .isKakaoTalkSharingAvailable()) {
                    final u = Uri.parse(ShareService.withUtm(url, 'kakao'));
                    final template = kakao.FeedTemplate(
                      content: kakao.Content(
                        title: shareTitle,
                        description: t('login_subtitle'),
                        imageUrl: Uri.parse(
                          'https://do.nulloongzi.com/logo.png',
                        ),
                        link: kakao.Link(webUrl: u, mobileWebUrl: u),
                      ),
                      buttons: [
                        kakao.Button(
                          title: t('kakao_view_btn'),
                          link: kakao.Link(webUrl: u, mobileWebUrl: u),
                        ),
                      ],
                    );
                    final talkUri = await kakao.ShareClient.instance
                        .shareDefault(template: template);
                    await kakao.ShareClient.instance.launchKakaoTalk(talkUri);
                    sent = true;
                  }
                } catch (_) {}
                if (!sent) {
                  try {
                    await ShareService.osShare(
                      '$shareTitle\n${ShareService.withUtm(url, 'os_sheet')}',
                    );
                  } catch (_) {}
                }
              },
            ),
            _menuButton(
              label: t('share_copy'),
              onTap: () async {
                Navigator.pop(ctx);
                Track.event('share', {'method': 'copy', ...idP});
                await ShareService.copy(ShareService.withUtm(url, 'copy'));
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(t('link_copied'))));
                }
              },
            ),
            _menuButton(
              label: t('share_more'),
              onTap: () async {
                Navigator.pop(ctx);
                Track.event('share', {'method': 'web', ...idP});
                try {
                  await ShareService.osShare(
                    '$shareTitle\n${ShareService.withUtm(url, 'os_sheet')}',
                  );
                } catch (_) {}
              },
            ),
            const SizedBox(height: 2),
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF999999),
                textStyle: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              child: Text(t('share_close')),
            ),
          ],
        ),
      ),
    ),
  );
}

Widget _menuButton({
  required String label,
  String? hint,
  bool primary = false,
  required VoidCallback onTap,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 8),
    child: Material(
      color: primary ? NurungjiColors.yellow : const Color(0xFFF7F5EF),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontWeight: primary ? FontWeight.w800 : FontWeight.w700,
                  color: NurungjiColors.dark,
                  fontSize: 15,
                ),
              ),
              if (hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Text(
                    hint,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF7A5A14),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}
