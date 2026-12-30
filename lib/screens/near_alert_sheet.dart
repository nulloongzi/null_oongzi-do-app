// near_alert_sheet.dart — 새 동네 알림을 켜고 끄는 시트.
// 켜기 전 화면이 구글이 요구하는 사전 안내다: 권한 창보다 먼저, 다른 안내와 섞지 않고,
// '동의하고 켜기'를 눌러야만 권한을 묻는다. 닫거나 뒤로 가면 동의로 치지 않는다.
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart'
    show openAppSettings;
import 'package:url_launcher/url_launcher.dart';

import '../models/club.dart';
import '../models/pickup_spot.dart';
import '../services/i18n.dart';
import '../services/near_alert.dart';
import '../theme.dart';
import '../widgets/app_sheet.dart';
import '../widgets/form_parts.dart' show FormSubmitSpinner;

Future<void> showNearAlertSheet(
  BuildContext context, {
  required List<Club> clubs,
  required List<PickupSpot> spots,
}) => showAppSheet<void>(
  context,
  child: NearAlertSheet(clubs: clubs, spots: spots),
);

class NearAlertSheet extends StatefulWidget {
  const NearAlertSheet({
    super.key,
    required this.clubs,
    required this.spots,
    this.service,
  });

  final List<Club> clubs;
  final List<PickupSpot> spots;

  /// DI 시임 — 테스트에서 fake 주입.
  final NearAlertService? service;

  @override
  State<NearAlertSheet> createState() => _NearAlertSheetState();
}

class _NearAlertSheetState extends State<NearAlertSheet>
    with WidgetsBindingObserver {
  late final _service = widget.service ?? NearAlertService();
  NearAlertState? _state; // null: 아직 확인 중
  bool _busy = false;
  NearAlertResult? _failed; // 방금 켜지 못한 까닭

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // 휴대폰 설정에서 허용하고 돌아오면 바로 반영한다
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_busy) _refresh();
  }

  Future<void> _refresh() async {
    final s = await _service.state();
    if (s == NearAlertState.on) {
      // 막혔다가 풀렸으면 그사이 사라진 구역을 다시 건다
      await _service.sync(widget.clubs, widget.spots);
    }
    if (mounted) setState(() => _state = s);
  }

  Future<void> _turnOn() async {
    setState(() {
      _busy = true;
      _failed = null;
    });
    final r = await _service.enable(widget.clubs, widget.spots);
    if (!mounted) return;
    setState(() {
      _busy = false;
      if (r == NearAlertResult.on) {
        _state = NearAlertState.on;
      } else {
        _failed = r;
      }
    });
  }

  Future<void> _turnOff() async {
    await _service.disable();
    if (mounted) setState(() => _state = NearAlertState.off);
  }

  static const _text = TextStyle(
    fontSize: 15,
    height: 1.5,
    color: NurungjiColors.dark,
  );
  static const _sub = TextStyle(
    fontSize: 13,
    height: 1.5,
    color: NurungjiColors.brown,
  );

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SheetTitle(t('na_title')),
          Text(t('na_intro'), style: _text),
          const SizedBox(height: 14),
          ...switch (_state) {
            null => const [SizedBox(height: 120)],
            NearAlertState.off => _offBody(),
            NearAlertState.on => _onBody(),
            NearAlertState.blocked => _blockedBody(),
          },
          Center(
            child: TextButton(
              onPressed: () => launchUrl(
                Uri.parse('https://do.nulloongzi.com/privacy.html'),
                mode: LaunchMode.externalApplication,
              ),
              style: TextButton.styleFrom(
                foregroundColor: NurungjiColors.brown,
                textStyle: const TextStyle(
                  fontFamily: 'Pretendard',
                  fontSize: 12.5,
                ),
              ),
              child: Text(t('policy_privacy')),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _offBody() => [
    _box(Text(t('na_disclosure'), style: _text)),
    const SizedBox(height: 12),
    Text(t('na_how'), style: _sub),
    const SizedBox(height: 12),
    if (_failed == null)
      Text(t('na_always'), style: _sub)
    else
      Text(
        t(_failed == NearAlertResult.denied ? 'na_blocked' : 'na_error'),
        style: _text,
      ),
    const SizedBox(height: 16),
    if (_failed == NearAlertResult.denied) ...[
      OutlinedButton(onPressed: openAppSettings, child: Text(t('na_settings'))),
      const SizedBox(height: 8),
    ],
    ElevatedButton(
      onPressed: _busy ? null : _turnOn,
      // 첫 위치를 잡느라 몇 초 걸린다
      child: _busy
          ? const FormSubmitSpinner(color: NurungjiColors.brown)
          : Text(t('na_agree')),
    ),
    const SizedBox(height: 4),
    TextButton(
      onPressed: _busy ? null : () => Navigator.of(context).maybePop(),
      style: TextButton.styleFrom(foregroundColor: NurungjiColors.brown),
      child: Text(t('na_later')),
    ),
  ];

  List<Widget> _onBody() => [
    _box(Text(t('na_on'), style: _text.copyWith(fontWeight: FontWeight.w800))),
    const SizedBox(height: 12),
    Text(t('na_how'), style: _sub),
    const SizedBox(height: 16),
    OutlinedButton(onPressed: _turnOff, child: Text(t('na_turn_off'))),
  ];

  List<Widget> _blockedBody() => [
    _box(Text(t('na_blocked'), style: _text)),
    const SizedBox(height: 16),
    ElevatedButton(onPressed: openAppSettings, child: Text(t('na_settings'))),
    const SizedBox(height: 8),
    OutlinedButton(onPressed: _turnOff, child: Text(t('na_turn_off'))),
  ];

  Widget _box(Widget child) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
    ),
    child: child,
  );
}
