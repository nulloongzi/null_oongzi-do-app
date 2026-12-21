// map_picker.dart — 전체화면 네이버지도 + 중앙 핀. 확인 시 지도 중심 좌표 반환.
// 반환: (lat, lng) record 또는 null(취소). registration.js startMapPicker 대체.
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';
import '../services/deep_link_service.dart' show kCaptureMode;
import '../services/i18n.dart';
import '../theme.dart';

/// 캡처 시연용: '이 위치로'를 밖에서 누른다(값이 바뀌면 확정).
/// 시연은 손으로 버튼을 못 누르므로, 사용자가 누를 때와 **같은 코드 경로**를 탄다.
final ValueNotifier<int> mapPickerDemoConfirm = ValueNotifier<int>(0);

class MapPickerScreen extends StatefulWidget {
  final NLatLng initial;

  /// 확인 모드(웹 confirmLocationOnMap): 주소로 찾은 위치가 맞는지 저장 전에 보여 준다.
  /// 위에 '여기가 맞나요?' 안내를 띄우고, 건물이 구분되는 배율까지 당긴다.
  final bool confirm;

  /// 확인 모드에서 무엇으로 찾았는지 한 줄(장소 이름·주소). 없으면 생략.
  final String? matched;
  const MapPickerScreen({
    super.key,
    required this.initial,
    this.confirm = false,
    this.matched,
  });

  @override
  State<MapPickerScreen> createState() => _MapPickerScreenState();
}

class _MapPickerScreenState extends State<MapPickerScreen> {
  NaverMapController? _controller;

  @override
  void initState() {
    super.initState();
    if (kCaptureMode) mapPickerDemoConfirm.addListener(_confirm);
  }

  @override
  void dispose() {
    mapPickerDemoConfirm.removeListener(_confirm);
    super.dispose();
  }

  // 버튼과 시연이 공유하는 확정 경로.
  Future<void> _confirm() async {
    final pos = await _controller?.getCameraPosition();
    if (pos != null && mounted) {
      Navigator.pop(context, (pos.target.latitude, pos.target.longitude));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(t(widget.confirm ? 'mp_confirm_title' : 'map_pick_title')),
      ),
      body: Stack(
        alignment: Alignment.center,
        children: [
          NaverMap(
            options: NaverMapViewOptions(
              initialCameraPosition: NCameraPosition(
                target: widget.initial,
                // 확인 모드는 건물 한 채가 구분되는 배율로(웹 카카오 레벨 3 대응).
                // 멀리서 보면 '맞다'고 눌러버리기 쉽다.
                zoom: widget.confirm ? 17 : 15,
              ),
            ),
            onMapReady: (c) => _controller = c,
          ),
          // 중앙 고정 핀 (지도를 움직여 핀을 원하는 위치에)
          const IgnorePointer(
            child: Padding(
              padding: EdgeInsets.only(bottom: 44),
              child: Icon(
                Icons.location_on,
                size: 50,
                color: NurungjiColors.teal,
              ),
            ),
          ),
          if (widget.confirm)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                color: const Color(0xF7FFF8E1), // 웹 #mpConfirmPanel
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if ((widget.matched ?? '').isNotEmpty)
                      Text(
                        widget.matched!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF6D4C41),
                          height: 1.5,
                        ),
                      ),
                    Text(
                      t('mp_adjust_hint'),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF8D6E63),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 24,
            child: ElevatedButton(
              onPressed: _confirm,
              child: Text(
                t(widget.confirm ? 'mp_confirm_here' : 'map_pick_set'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
