// anchigi_record_table.dart — 기록 탭의 누적표. '이미지로 저장'의 누적표와 같은 줄이지만, 화면에서는
// 테두리 · 줄무늬 · 진한 머리줄 없이 가는 줄과 옅은 자리 색만 써서 가볍게 둔다. 좁은 화면에서는 이름과 출전 · 대기를 왼쪽에 붙잡고 경기 칸만 옆으로 민다.
import 'dart:math' show max;

import 'package:flutter/material.dart';

import '../../services/anchigi/anchigi_store.dart';
import '../../services/anchigi/anchigi_summary.dart';
import '../../services/i18n.dart';
import '../../theme.dart';
import 'anchigi_common.dart';
import 'anchigi_image.dart';

class AnchigiRecordTable extends StatelessWidget {
  final AnchigiStore store;

  const AnchigiRecordTable({super.key, required this.store});

  static const _gameW = 35.0;

  @override
  Widget build(BuildContext context) {
    final rounds = <ImageRound>[
      for (final r in store.pastRounds)
        (round: r.round, games: r.games, sport: r.sport),
    ];
    final (sum, rows) = anchigiTableRows(rounds, store.players);
    final scale = MediaQuery.textScalerOf(context);
    final headH = max(30.0, scale.scale(30)), rowH = max(36.0, scale.scale(36));

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 138,
          child: Column(
            children: [
              _head(headH, [
                Expanded(child: _headText(t('ag_th_name'), TextAlign.left)),
                SizedBox(width: 32, child: _headText(t('ag_th_play'))),
                SizedBox(width: 32, child: _headText(t('ag_th_bench'))),
              ]),
              for (final (i, r) in rows.indexed)
                _line(i, r.r.id, rowH, [
                  Expanded(child: _name(r.r.name, r.late)),
                  SizedBox(
                    width: 32,
                    child: _num('${r.r.play}', NurungjiColors.dark, 14),
                  ),
                  SizedBox(
                    width: 32,
                    child: _num(
                      '${r.r.bench}',
                      NurungjiColors.brown,
                      12,
                      FontWeight.w500,
                    ),
                  ),
                ]),
            ],
          ),
        ),
        Container(width: 1, height: headH + rowH * rows.length, color: kAgLine),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: ConstrainedBox(
                constraints: BoxConstraints(minWidth: box.maxWidth),
                child: IntrinsicWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _head(headH, [
                        for (final (i, c) in sum.cols.indexed)
                          _game(
                            i > 0 && c.game == 1,
                            _headText('${c.round}-${c.game}'),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: _headText(t('ag_img_detail')),
                        ),
                      ]),
                      for (final (i, r) in rows.indexed)
                        _line(i, r.r.id, rowH, [
                          for (final (k, v) in r.r.cells.indexed)
                            _game(k > 0 && sum.cols[k].game == 1, _cell(v)),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            child: Text(
                              r.detail,
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: NurungjiColors.brown,
                              ),
                            ),
                          ),
                        ]),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _head(double h, List<Widget> children) => Container(
    height: h,
    decoration: const BoxDecoration(
      border: Border(bottom: BorderSide(color: kAgLine)),
    ),
    child: Row(children: children),
  );

  Widget _headText(String s, [TextAlign align = TextAlign.center]) => Text(
    s,
    maxLines: 1,
    textAlign: align,
    style: const TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w600,
      color: NurungjiColors.brown,
    ),
  );

  /// 한 사람 줄. 누르면 그 사람을 다른 탭에서도 짚어 준다.
  Widget _line(int i, String id, double h, List<Widget> children) =>
      GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => store.pick(id),
        child: Container(
          height: h,
          decoration: BoxDecoration(
            color: store.picked == id ? kAgPicked : null,
            border: i == 0
                ? null
                : const Border(top: BorderSide(color: kAgHair)),
          ),
          child: Row(children: children),
        ),
      );

  /// '오스틴(Austin)' 은 괄호 안을 아랫줄 작은 글씨로 — 이름 칸이 좁아야 경기가 더 보인다.
  Widget _name(String name, String late) {
    final m = RegExp(r'^(.+?)\s*(\([^()]+\))$').firstMatch(name);
    final sub = [if (m != null) m[2]!, if (late.isNotEmpty) late].join(' ');
    Widget text(String s, TextStyle style) =>
        Text(s, maxLines: 1, overflow: TextOverflow.ellipsis, style: style);
    return Padding(
      padding: const EdgeInsets.only(right: 2),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          text(
            m?[1] ?? name,
            const TextStyle(
              fontSize: 13,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: NurungjiColors.dark,
            ),
          ),
          if (sub.isNotEmpty)
            text(
              sub,
              const TextStyle(
                fontSize: 10,
                height: 1.15,
                fontWeight: FontWeight.w600,
                color: NurungjiColors.brown,
              ),
            ),
        ],
      ),
    );
  }

  Widget _num(
    String s,
    Color color,
    double size, [
    FontWeight weight = FontWeight.w800,
  ]) => Text(
    s,
    textAlign: TextAlign.center,
    style: TextStyle(fontSize: size, fontWeight: weight, color: color),
  );

  /// 경기 한 칸. 라운드가 바뀌는 자리([first])에 세로줄.
  Widget _game(bool first, Widget child) => Container(
    width: _gameW,
    alignment: Alignment.center,
    decoration: first
        ? const BoxDecoration(
            border: Border(left: BorderSide(color: kAgLine)),
          )
        : null,
    child: child,
  );

  Widget _cell(String v) => v.isEmpty || v == kRestCell
      ? Text(
          v.isEmpty ? '–' : t('ag_img_rest'),
          maxLines: 1,
          style: const TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w400,
            color: NurungjiColors.brown,
          ),
        )
      : AgPosTag(v, width: 30, soft: true);
}
