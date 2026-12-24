// anchigi_image_dialog.dart — '이미지로 저장' 창. 그림을 골라 보고 한꺼번에 또는 한 장씩 갤러리에 저장하거나 공유한다.
// 웹 js/anchigi-image.js 의 그림 창과 같은 구성(가운데 팝업 · 고르는 줄 · 미리보기)이고,
// 버튼은 '모두 갤러리에 저장'이 하나 더 있다.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../services/anchigi/anchigi_store.dart';
import '../../services/i18n.dart';
import '../../services/story_share.dart';
import '../../theme.dart';
import '../dialog_buttons.dart';
import 'anchigi_common.dart';
import 'anchigi_image.dart';

Future<void> showAnchigiImages(BuildContext context, AnchigiStore store) =>
    showDialog<void>(
      context: context,
      builder: (_) => AnchigiImageDialog(data: AnchigiImageData.of(store)),
    );

class AnchigiImageDialog extends StatefulWidget {
  final AnchigiImageData data;

  const AnchigiImageDialog({super.key, required this.data});

  @override
  State<AnchigiImageDialog> createState() => _AnchigiImageDialogState();
}

class _AnchigiImageDialogState extends State<AnchigiImageDialog> {
  List<AnchigiShot>? _shots;
  int _at = 0;
  bool _busy = false;

  /// 버튼 아래 한 줄(저장했어요 · 못 했어요). 스낵바는 팝업 뒤에 깔려 안 보인다.
  String _note = '';

  @override
  void initState() {
    super.initState();
    _make();
  }

  Future<void> _make() async {
    try {
      final shots = await renderAnchigiImages(widget.data);
      if (mounted) setState(() => _shots = shots);
    } catch (e) {
      debugPrint('anchigi image: $e');
      if (mounted) setState(() => _note = t('ag_img_fail'));
    }
  }

  /// 하는 동안 버튼을 잠그고, 끝나면 돌려준 말을 버튼 아래에 띄운다.
  Future<void> _run(Future<String> Function() job, String failed) async {
    setState(() {
      _busy = true;
      _note = '';
    });
    var note = failed;
    try {
      note = await job();
    } catch (e) {
      debugPrint('anchigi image: $e');
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _note = note;
    });
  }

  Future<String> _save() async {
    final s = _shots![_at];
    return t(
      await savePngToGallery(s.png, s.name) ? 'ag_img_saved' : 'frame_denied',
    );
  }

  /// 차례대로 갤러리에. 하다가 막히면 몇 장까지 됐는지 알려 준다.
  Future<String> _saveAll() async {
    final shots = _shots!;
    var done = 0;
    try {
      for (final s in shots) {
        if (!await savePngToGallery(s.png, s.name)) return t('frame_denied');
        done++;
      }
    } catch (e) {
      if (done == 0) rethrow;
      debugPrint('anchigi image: $e');
      return tf('ag_img_saved_some', {'n': '${shots.length}', 'k': '$done'});
    }
    return tf('ag_img_saved_all', {'n': '$done'});
  }

  Future<String> _share() async {
    final dir = await getTemporaryDirectory();
    final files = <XFile>[];
    for (final s in _shots!) {
      final f = File('${dir.path}/${s.name}.png');
      await f.writeAsBytes(s.png);
      files.add(XFile(f.path, mimeType: 'image/png'));
    }
    await Share.shareXFiles(files);
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final shots = _shots;
    return Dialog(
      backgroundColor: Colors.white,
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(NurungjiRadius.dialog),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      t('ag_img_btn'),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: NurungjiColors.dark,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: t('ag_img_close'),
                    icon: const Icon(Icons.close, color: NurungjiColors.brown),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
              if (shots == null)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: _line(_note.isEmpty ? t('ag_img_making') : _note),
                )
              else ...[
                _picker(shots),
                const SizedBox(height: 10),
                Flexible(
                  child: Container(
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: NurungjiColors.bg,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: const Color(0x33846755)),
                    ),
                    child: SingleChildScrollView(
                      // 다른 그림을 고르면 맨 위부터
                      key: ValueKey(_at),
                      child: Image.memory(
                        shots[_at].png,
                        width: double.infinity,
                        fit: BoxFit.fitWidth,
                        semanticLabel: shots[_at].label,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                if (shots.length > 1) ...[
                  SizedBox(
                    width: double.infinity,
                    child: DialogBtn.primary(
                      tf('ag_img_save_all', {'n': '${shots.length}'}),
                      onPressed: _busy
                          ? null
                          : () => _run(_saveAll, t('ag_img_save_fail')),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: DialogBtn.ghost(
                        t('ag_img_share_all'),
                        onPressed: _busy
                            ? null
                            : () => _run(_share, t('err_share')),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: DialogBtn.ghost(
                        t('ag_img_save_one'),
                        onPressed: _busy
                            ? null
                            : () => _run(_save, t('ag_img_save_fail')),
                      ),
                    ),
                  ],
                ),
                if (_note.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: _line(_note),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _picker(List<AnchigiShot> shots) {
    final row = AgSegmented(
      options: [
        for (var i = 0; i < shots.length; i++)
          (value: '$i', label: shots[i].label, sub: null),
      ],
      selected: '$_at',
      onChanged: (v) => setState(() {
        _at = int.parse(v);
        _note = '';
      }),
    );
    // 라운드가 많으면 옆으로 넘긴다
    return LayoutBuilder(
      builder: (_, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SizedBox(
          width: shots.length * 60 > box.maxWidth
              ? shots.length * 60
              : box.maxWidth,
          child: row,
        ),
      ),
    );
  }

  Widget _line(String s) => Semantics(
    liveRegion: true,
    child: Text(
      s,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: NurungjiColors.brown,
      ),
    ),
  );
}
