// login_screen.dart — 네이티브 구글/카카오/네이버/이메일 로그인.
// 웹 auth.js + social-auth.js 대응: 소셜 로그인은 제공자 SDK → CF 커스텀 토큰.
// 진행 중에는 제공자별 반투명 테마 레이어(AuthLoadingLayer)로 상태를 보여준다 —
// 카카오/네이버는 즉시, 구글/이메일은 800ms 이상 걸릴 때만(빠른 로그인 번쩍임 방지).
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import '../services/analytics.dart';
import '../services/i18n.dart';
import '../services/profile_service.dart';
import '../services/social_auth_service.dart';
import '../theme.dart';
import '../widgets/auth_loading_layer.dart';
import '../widgets/center_popup.dart';
import '../widgets/form_parts.dart';
import '../widgets/google_g.dart';

/// 로그인 팝업을 띄운다. 로그인했으면 true.
/// 화면을 갈아끼우지 않고 웹처럼 지금 화면 위에 카드로 뜬다 — 등록 폼에서 열어도 쓰던 내용이 뒤에 남는다.
Future<bool?> openLogin(BuildContext context, {String? hint}) =>
    Navigator.of(context).push<bool>(
      PageRouteBuilder<bool>(
        opaque: false,
        transitionDuration: const Duration(milliseconds: 300),
        reverseTransitionDuration: const Duration(milliseconds: 200),
        pageBuilder: (_, _, _) => LoginScreen(hint: hint),
        transitionsBuilder: (_, anim, _, child) =>
            FadeTransition(opacity: anim, child: child),
      ),
    );

class LoginScreen extends StatefulWidget {
  /// 로그인 화면을 연 이유(예: 팀 등록 마무리). 있으면 부제 아래에 띄운다.
  final String? hint;
  const LoginScreen({super.key, this.hint});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _pw = TextEditingController();
  String? _error;
  String _lastProvider = ''; // 지난 로그인 수단 → 해당 버튼에 칩 표시

  // 진행 표시 상태: null이면 유휴. 오버레이는 _overlayVisible일 때만 그린다.
  AuthLoadingTheme? _busyTheme;
  bool _overlayVisible = false;
  Timer? _delayTimer;

  bool get _busy => _busyTheme != null;

  // Firebase '웹 클라이언트 ID'(google-services.json oauth_client type=3).
  // Android에서 Firebase용 idToken을 받으려면 serverClientId로 이 값을 넘겨야 함.
  static const _webClientId =
      '1024551952678-memm6flqg5t62tu24jti0rsegt9jigfr.apps.googleusercontent.com';

  @override
  void initState() {
    super.initState();
    SocialAuthService.lastProvider().then((p) {
      if (mounted && p.isNotEmpty) setState(() => _lastProvider = p);
    });
  }

  // 진행 표시 시작. delayMs > 0이면 그 시간 안에 끝나는 로그인엔 오버레이가 아예 안 뜬다.
  void _startBusy(AuthLoadingTheme theme, {int delayMs = 0}) {
    _delayTimer?.cancel();
    setState(() {
      _busyTheme = theme;
      _error = null;
      _overlayVisible = delayMs <= 0;
    });
    if (delayMs > 0) {
      _delayTimer = Timer(Duration(milliseconds: delayMs), () {
        if (mounted && _busyTheme != null) {
          setState(() => _overlayVisible = true);
        }
      });
    }
  }

  void _endBusy() {
    _delayTimer?.cancel();
    _delayTimer = null;
    if (mounted) {
      setState(() {
        _busyTheme = null;
        _overlayVisible = false;
      });
    }
  }

  Future<void> _googleSignIn() async {
    _startBusy(AuthLoadingTheme.google, delayMs: 800);
    try {
      final gsi = GoogleSignIn(serverClientId: _webClientId);
      final account = await gsi.signIn();
      if (account == null) {
        _endBusy(); // 사용자가 취소
        return;
      }
      final auth = await account.authentication;
      final credential = GoogleAuthProvider.credential(
        idToken: auth.idToken,
        accessToken: auth.accessToken,
      );
      final cred = await FirebaseAuth.instance.signInWithCredential(credential);
      await SocialAuthService.rememberProvider('google');
      Track.event('login', {'method': 'google'});
      // 소셜 첫 로그인 = 가입. 예전엔 이메일 가입만 sign_up 을 보내 가입이 과소집계됐다.
      if (cred.additionalUserInfo?.isNewUser ?? false) {
        Track.event('sign_up', {'method': 'google'});
      }
      await _afterLogin();
    } catch (e) {
      if (mounted) setState(() => _error = t('login_google_fail'));
    } finally {
      _endBusy();
    }
  }

  Future<void> _kakaoSignIn() async {
    _startBusy(AuthLoadingTheme.kakao);
    try {
      final isNew = await SocialAuthService().loginWithKakao();
      Track.event('login', {'method': 'kakao'});
      if (isNew) Track.event('sign_up', {'method': 'kakao'});
      await _afterLogin();
    } on SocialAuthCancelled {
      // 사용자가 취소 — 에러 문구 없이 조용히 복귀
    } catch (e) {
      if (mounted) setState(() => _error = t('login_kakao_fail'));
    } finally {
      _endBusy();
    }
  }

  Future<void> _naverSignIn() async {
    _startBusy(AuthLoadingTheme.naver);
    try {
      final isNew = await SocialAuthService().loginWithNaver();
      Track.event('login', {'method': 'naver'});
      if (isNew) Track.event('sign_up', {'method': 'naver'});
      await _afterLogin();
    } on SocialAuthCancelled {
      // 사용자가 취소
    } catch (e) {
      if (mounted) setState(() => _error = t('login_naver_fail'));
    } finally {
      _endBusy();
    }
  }

  Future<void> _emailAuth({required bool signUp}) async {
    // 누룽지도 계정 지연 시 이스터에그: 노란 습기(스팀) 레이어
    _startBusy(AuthLoadingTheme.rice, delayMs: 800);
    try {
      final email = _email.text.trim();
      final pw = _pw.text;
      if (signUp) {
        await FirebaseAuth.instance.createUserWithEmailAndPassword(
          email: email,
          password: pw,
        );
        Track.event('sign_up', {'method': 'email'});
      } else {
        await FirebaseAuth.instance.signInWithEmailAndPassword(
          email: email,
          password: pw,
        );
        Track.event('login', {'method': 'email'});
      }
      await _afterLogin();
    } on FirebaseAuthException catch (_) {
      if (mounted) setState(() => _error = t('login_err'));
    } catch (_) {
      if (mounted) setState(() => _error = t('login_err'));
    } finally {
      _endBusy();
    }
  }

  // 로그인 성공 공통: 밥이름 프로필 보장(조용히) 후, push로 열렸으면 지도로 복귀.
  Future<void> _afterLogin() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      try {
        await ProfileService().ensureProfile(uid);
      } catch (_) {}
    }
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  void dispose() {
    _delayTimer?.cancel();
    _email.dispose();
    _pw.dispose();
    super.dispose();
  }

  // 소셜 로그인 버튼 (웹 .btn-google-login 대응). 지난 수단이면 "지난번에 사용" 칩.
  Widget _providerBtn({
    required String providerKey,
    required Widget icon,
    required String label,
    required Color bg,
    required Color fg,
    required VoidCallback onTap,
  }) => _LoginButton(
    bg: bg,
    fg: fg,
    fontSize: 15,
    border: bg == Colors.white ? const Color(0x14000000) : bg,
    onPressed: _busy ? null : onTap,
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        icon,
        const SizedBox(width: 12),
        Flexible(child: Text(label)),
        if (_lastProvider == providerKey)
          Container(
            margin: const EdgeInsets.only(left: 8),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0x1F000000),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              t('login_last_used'),
              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
            ),
          ),
      ],
    ),
  );

  // 웹 .auth-input
  InputDecoration _inputDeco(String hint) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(NurungjiRadius.button),
      borderSide: BorderSide(color: c, width: w),
    );
    return InputDecoration(
      hintText: hint,
      fillColor: const Color(0xCCFFFFFF),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
      enabledBorder: border(const Color(0x338D6E63)),
      focusedBorder: border(NurungjiColors.yellow, 2),
    );
  }

  @override
  Widget build(BuildContext context) {
    const inputStyle = TextStyle(fontSize: 15, color: NurungjiColors.dark);
    final size = MediaQuery.sizeOf(context);
    return Scaffold(
      backgroundColor: Colors.transparent, // 뒤에 있던 화면(지도·폼)이 비친다
      body: Stack(
        children: [
          CenterPopup(
            onBarrierTap: _busy ? () {} : null,
            child: SizedBox(
              width: math.min(size.width * 0.85, 340),
              child: GlassCard(
                padding: EdgeInsets.zero,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 30,
                  ),
                  child: AutofillGroup(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 웹 .reg-login-hint: 왜 로그인하는지·쓴 내용이 남는다는 안내
                        if (widget.hint != null) ...[
                          FormTip(widget.hint!),
                          const SizedBox(height: 14),
                        ],
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 12),
                            child: Text(
                              _error!,
                              style:
                                  fieldErrorStyle, // 웹 .field-error 와 같은 색·크기
                              textAlign: TextAlign.center,
                            ),
                          ),
                        _providerBtn(
                          providerKey: 'google',
                          icon: const GoogleG(),
                          label: t('login_google'),
                          bg: Colors.white,
                          fg: NurungjiColors.dark,
                          onTap: _googleSignIn,
                        ),
                        const SizedBox(height: 12),
                        _providerBtn(
                          providerKey: 'kakao',
                          icon: const Text(
                            '💬',
                            style: TextStyle(fontSize: 17, height: 1),
                          ),
                          label: t('login_kakao'),
                          bg: const Color(0xFFFEE500),
                          fg: const Color(0xFF191600),
                          onTap: _kakaoSignIn,
                        ),
                        // 네이버: client secret 설정 전엔 버튼 숨김 (웹 hideUnconfigured 대응)
                        if (kNaverLoginConfigured) ...[
                          const SizedBox(height: 12),
                          _providerBtn(
                            providerKey: 'naver',
                            icon: const Text(
                              'N',
                              style: TextStyle(
                                fontSize: 16,
                                height: 1,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            label: t('login_naver'),
                            bg: const Color(0xFF03C75A),
                            fg: Colors.white,
                            onTap: _naverSignIn,
                          ),
                        ],
                        const _OrDivider(),
                        TextField(
                          controller: _email,
                          style: inputStyle,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          decoration: _inputDeco(t('email')),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: _pw,
                          style: inputStyle,
                          obscureText: true,
                          autofillHints: const [AutofillHints.password],
                          decoration: _inputDeco(t('password')),
                        ),
                        const SizedBox(height: 22),
                        Row(
                          children: [
                            Expanded(
                              child: _LoginButton(
                                bg: NurungjiColors.yellow,
                                fg: NurungjiColors.dark,
                                border: NurungjiColors.yellow,
                                shadow: const Color(0x4DFAC710),
                                onPressed: _busy
                                    ? null
                                    : () => _emailAuth(signUp: false),
                                child: Text(t('sign_in')),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: _LoginButton(
                                bg: const Color(0xE6FFFFFF),
                                fg: NurungjiColors.dark,
                                border: Colors.white,
                                onPressed: _busy
                                    ? null
                                    : () => _emailAuth(signUp: true),
                                child: Text(t('sign_up')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          // 진행 안내: 반투명 테마 레이어 (지도/로그인 화면이 비쳐 보임)
          if (_overlayVisible && _busyTheme != null)
            AuthLoadingLayer(theme: _busyTheme!, onCancel: _endBusy),
        ],
      ),
    );
  }
}

// 웹 .btn-google-login · .btn-auth 가 함께 쓰는 모양(모서리 14 · 안쪽 14 · 700).
class _LoginButton extends StatelessWidget {
  final Color bg;
  final Color fg;
  final Color border;
  final Color shadow;
  final double fontSize;
  final VoidCallback? onPressed;
  final Widget child;
  const _LoginButton({
    required this.bg,
    required this.fg,
    required this.border,
    required this.onPressed,
    required this.child,
    this.shadow = const Color(0x0D5D4037),
    this.fontSize = 14,
  });

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(NurungjiRadius.button),
      boxShadow: [
        BoxShadow(color: shadow, blurRadius: 13, offset: const Offset(0, 4)),
      ],
    ),
    child: ElevatedButton(
      onPressed: onPressed,
      style: ElevatedButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        side: BorderSide(color: border),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        textStyle: TextStyle(
          fontFamily: 'Pretendard',
          fontSize: fontSize,
          fontWeight: FontWeight.w700,
        ),
      ),
      child: child,
    ),
  );
}

// '또는' 구분선(웹 .divider)
class _OrDivider extends StatelessWidget {
  const _OrDivider();

  @override
  Widget build(BuildContext context) {
    const line = Expanded(child: Divider(height: 1, color: Color(0x3384675D)));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Row(
        children: [
          line,
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              t('login_or'),
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: NurungjiColors.brown,
              ),
            ),
          ),
          line,
        ],
      ),
    );
  }
}
