// place_spot_screen.dart — 내 장소 확인: 가운데 핀 아래로 지도를 움직여 자리를 맞추고 이름을 붙인다(웹 #placeSpot).
// 정한 MyPlace 를 돌려주며 닫힌다. 위치 권한은 쓰지 않는다.
import 'package:flutter/material.dart';
import 'package:flutter_naver_map/flutter_naver_map.dart';

import '../services/i18n.dart';
import '../services/my_places.dart';
import '../services/place_search.dart';
import '../theme.dart';
import '../widgets/chip_select.dart';
import '../widgets/form_parts.dart';
import '../widgets/map_round_button.dart';

/// 지도를 그리고, 멈출 때마다 가운데 좌표를 알린다.
typedef SpotMap = Widget Function(LatLng start, ValueChanged<LatLng> onStop);

class PlaceSpotScreen extends StatefulWidget {
  /// 처음 자리. 이름과 주소가 비어 있으면 그 자리의 주소부터 찾는다.
  final PlaceSpot spot;

  /// 고를 수 있는 이름들(이미 쓴 이름은 빼고).
  final List<String> names;

  /// 처음 골라 둘 이름. [names] 에 없으면 '직접 입력' 칸에 넣는다.
  final String name;
  final Future<String?> Function(LatLng) addressOf;
  final SpotMap? map;

  const PlaceSpotScreen({
    super.key,
    required this.spot,
    required this.names,
    required this.name,
    this.addressOf = addressAt,
    this.map,
  });

  @override
  State<PlaceSpotScreen> createState() => _PlaceSpotScreenState();
}

class _PlaceSpotScreenState extends State<PlaceSpotScreen> {
  late PlaceSpot? _spot = widget.spot.title.isEmpty ? null : widget.spot;
  late String? _name = widget.names.contains(widget.name)
      ? widget.name
      : null; // null = 직접 입력
  final _own = TextEditingController();
  String? _error;
  int _turn = 0; // 늦게 온 옛 주소가 새 주소를 덮지 않게

  @override
  void initState() {
    super.initState();
    if (_name == null) _own.text = widget.name;
    if (_spot == null) _read(widget.spot.at);
  }

  @override
  void dispose() {
    _own.dispose();
    super.dispose();
  }

  void _onStop(LatLng at) {
    // 고른 자리 그대로면 장소 이름을 지키고, 옮겼으면 주소를 다시 읽는다
    if (_spot case final s? when placeKm(s.at, at) < 0.01) return;
    _read(at);
  }

  Future<void> _read(LatLng at) async {
    final mine = ++_turn;
    if (_spot != null) setState(() => _spot = null);
    final addr = await widget.addressOf(at);
    if (!mounted || mine != _turn) return;
    setState(() => _spot = PlaceSpot(road: addr ?? t('f_map_loc'), at: at));
  }

  void _save() {
    final spot = _spot;
    final name = _name ?? _own.text.trim();
    if (name.isEmpty) {
      setState(() => _error = t('pl_err_name'));
      return;
    }
    if (spot == null) return;
    Navigator.pop(context, MyPlace(name: name, addr: spot.line, at: spot.at));
  }

  @override
  Widget build(BuildContext context) {
    final start = widget.spot.at;
    return Scaffold(
      backgroundColor: NurungjiColors.bg,
      body: Column(
        children: [
          Expanded(
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // 시트의 둥근 모서리 뒤까지 지도를 깐다. 핀은 이 칸의 한가운데
                Positioned.fill(
                  bottom: -NurungjiRadius.sheet,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child:
                            widget.map?.call(start, _onStop) ??
                            _NaverSpotMap(
                              start: start,
                              // 고른 자리는 건물 한 채가 구분되게 당긴다
                              zoom: widget.spot.title.isEmpty ? 14 : 17,
                              onStop: _onStop,
                            ),
                      ),
                      const IgnorePointer(
                        child: Padding(
                          padding: EdgeInsets.only(bottom: 51), // 핀 끝이 한가운데
                          child: Image(
                            image: AssetImage(
                              'assets/markers/marker_brown.png',
                            ),
                            width: 43,
                            height: 57,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  top: MediaQuery.paddingOf(context).top + 12,
                  left: 12,
                  right: 12,
                  child: Row(
                    children: [
                      MapRoundButton(
                        key: const ValueKey('sp_back'),
                        icon: Icons.arrow_back_ios_new_rounded,
                        label: MaterialLocalizations.of(
                          context,
                        ).backButtonTooltip,
                        onTap: () => Navigator.pop(context),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 40),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          alignment: Alignment.center,
                          decoration: mapFloating(BorderRadius.circular(999)),
                          child: Text(
                            t('mp_adjust_hint'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: NurungjiColors.dark,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          _panel(),
        ],
      ),
    );
  }

  Widget _panel() {
    final spot = _spot;
    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.6,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(NurungjiRadius.sheet),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x265D4037),
            blurRadius: 28,
            offset: Offset(0, -6),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  spot?.title ?? t('pl_locating'),
                  key: const ValueKey('sp_title'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 19,
                    height: 1.3,
                    fontWeight: FontWeight.w800,
                    color: NurungjiColors.dark,
                  ),
                ),
              ),
              Text(
                spot == null || spot.name.isEmpty ? '' : spot.address,
                style: const TextStyle(
                  fontSize: 13,
                  color: NurungjiColors.brown,
                ),
              ),
              const SizedBox(height: 10),
              FormGroup(
                t('pl_name_label'),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final n in [...widget.names, null])
                          SelectChip(
                            label: n ?? t('pl_n_own'),
                            dense: true,
                            selected: n == _name,
                            onSelected: (_) => setState(() {
                              _name = n;
                              _error = null;
                            }),
                          ),
                      ],
                    ),
                    if (_name == null) ...[
                      const SizedBox(height: 8),
                      TextField(
                        key: const ValueKey('sp_name'),
                        controller: _own,
                        maxLength: 12,
                        textInputAction: TextInputAction.done,
                        onChanged: (_) {
                          if (_error != null) setState(() => _error = null);
                        },
                        decoration: InputDecoration(
                          hintText: t('pl_name_ph'),
                          errorText: _error,
                          counterText: '',
                        ),
                      ),
                    ],
                  ],
                ),
                invalid: _error != null,
              ),
              ElevatedButton(
                key: const ValueKey('sp_save'),
                onPressed: spot == null ? null : _save,
                style: formSubmitStyle,
                child: Text(t('pl_save')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NaverSpotMap extends StatefulWidget {
  final LatLng start;
  final double zoom;
  final ValueChanged<LatLng> onStop;
  const _NaverSpotMap({
    required this.start,
    required this.zoom,
    required this.onStop,
  });

  @override
  State<_NaverSpotMap> createState() => _NaverSpotMapState();
}

class _NaverSpotMapState extends State<_NaverSpotMap> {
  NaverMapController? _map;

  Future<void> _idle() async {
    final at = (await _map?.getCameraPosition())?.target;
    if (at != null && mounted) {
      widget.onStop((lat: at.latitude, lng: at.longitude));
    }
  }

  @override
  Widget build(BuildContext context) => NaverMap(
    options: NaverMapViewOptions(
      initialCameraPosition: NCameraPosition(
        target: NLatLng(widget.start.lat, widget.start.lng),
        zoom: widget.zoom,
      ),
      logoMargin: const EdgeInsets.only(
        left: 12,
        bottom: NurungjiRadius.sheet + 8,
      ),
    ),
    onMapReady: (c) => _map = c,
    onCameraIdle: _idle,
  );
}
