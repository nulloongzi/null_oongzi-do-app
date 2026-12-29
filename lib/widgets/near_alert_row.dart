// near_alert_row.dart — 📣 자리 창 맨 아래의 '새 동네 알림' 한 줄(안드로이드만).
// 켜기는 사전 안내 시트(near_alert_sheet.dart)로 넘기고, 끄기는 여기서 바로 한다.
// 휴대폰 설정에서 위치나 알림을 막으면 여기서도 막혔다고 보인다.
import 'package:flutter/material.dart';

import '../services/i18n.dart';
import '../services/near_alert.dart';
import '../theme.dart';

class NearAlertRow extends StatefulWidget {
  const NearAlertRow({
    super.key,
    required this.onOpen,
    required this.onSync,
    this.service,
  });

  /// 안내 시트 열기.
  final VoidCallback onOpen;

  /// 켜져 있을 때 장소 목록을 다시 넘긴다 — 설정에서 막혔다 풀리면 구역을 새로 걸어야 한다.
  final VoidCallback onSync;

  /// DI 시임 — 테스트에서 fake 주입.
  final NearAlertService? service;

  @override
  State<NearAlertRow> createState() => _NearAlertRowState();
}

class _NearAlertRowState extends State<NearAlertRow>
    with WidgetsBindingObserver {
  late final _service = widget.service ?? NearAlertService();
  NearAlertState? _state; // null: 아직 확인 중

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

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    final s = await _service.state();
    if (!mounted) return;
    if (s == NearAlertState.on) widget.onSync();
    setState(() => _state = s);
  }

  Future<void> _turnOff() async {
    await _service.disable();
    if (mounted) setState(() => _state = NearAlertState.off);
  }

  @override
  Widget build(BuildContext context) {
    final s = _state;
    final (text, label, onTap) = switch (s) {
      NearAlertState.on => (t('na_row_on'), t('na_turn_off'), _turnOff),
      NearAlertState.blocked => (
        t('na_row_blocked'),
        t('na_row_fix'),
        widget.onOpen,
      ),
      _ => (t('na_row_off'), t('na_row_get'), widget.onOpen),
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 17, color: Color(0xFFEFE8DC)),
        Row(
          children: [
            Expanded(
              child: Text(
                text,
                style: const TextStyle(
                  fontSize: 14,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: NurungjiColors.dark,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              key: const ValueKey('near_alert_row'),
              style: OutlinedButton.styleFrom(
                foregroundColor: NurungjiColors.dark,
                minimumSize: const Size(0, 40),
                padding: const EdgeInsets.symmetric(horizontal: 12),
              ),
              onPressed: s == null ? null : onTap,
              child: Text(label),
            ),
          ],
        ),
      ],
    );
  }
}
