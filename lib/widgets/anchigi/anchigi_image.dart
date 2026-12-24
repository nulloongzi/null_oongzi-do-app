// anchigi_image.dart — 안치기 누적표 · 라운드 배치를 PNG 로 그린다. 웹 js/anchigi-image.js 와
// 같은 숫자 · 같은 순서라, 한쪽을 바꾸면 다른 쪽도 같이 바꾼다.
//   · 누적표     — 누가 몇 번째 경기에 어느 자리로 뛰고 쉬는지 한 장
//   · 라운드 배치 — 라운드마다 한 장. 폰에서 이름이 크게 보이게 경기를 세로로 쌓는다(폭 1080)
// 캔버스 안에는 이모지를 쓰지 않는다(웹 docs/design-system.md §7-3).
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../models/anchigi/anchigi_constants.dart';
import '../../models/anchigi/anchigi_player.dart';
import '../../models/anchigi/anchigi_round.dart';
import '../../models/anchigi/anchigi_schedule.dart';
import '../../services/anchigi/anchigi_store.dart';
import '../../services/anchigi/anchigi_summary.dart';
import '../../services/i18n.dart';
import '../../theme.dart';
import '../share_card_kit.dart';
import '../story_card.dart' show loadBrandLogo;
import 'anchigi_colors.dart';
import 'anchigi_common.dart';
import 'anchigi_court.dart';
import 'anchigi_day_bar.dart';

/// 만든 그림 한 장.
typedef AnchigiShot = ({String label, String name, Uint8List png});

/// 그림을 그리는 데 필요한 것만 저장소에서 떠 온다.
class AnchigiImageData {
  final List<ImageRound> rounds;
  final List<AnchigiPlayer> players;
  final AnchigiSchedule schedule;
  final int nGames;

  /// '12월 26일 (토) · 정기 픽업'. 날짜도 이름도 없으면 빈 문자열.
  final String day;

  /// 파일 이름 앞부분.
  final String fileBase;

  const AnchigiImageData({
    required this.rounds,
    required this.players,
    required this.schedule,
    required this.nGames,
    this.day = '',
    this.fileBase = 'anchigi',
  });

  factory AnchigiImageData.of(AnchigiStore s) {
    final d = s.currentDay;
    return AnchigiImageData(
      rounds: [
        for (final r in s.pastRounds)
          (round: r.round, games: r.games, sport: r.sport),
        // 하루치를 뽑았으면 남은 라운드까지.
        for (final r in s.plannedRounds)
          (round: r.round, games: r.games, sport: r.sport),
      ],
      players: List.of(s.players),
      schedule: s.schedule.copy(),
      nGames: s.nGames,
      day: d.date.isEmpty ? d.title : anchigiDayLabel(d),
      fileBase: d.date.isEmpty ? 'anchigi' : 'anchigi-${d.date}',
    );
  }

  String start(ImageRound r, int gi) =>
      formatTime(schedule.gameStartMin(r.round, gi, nGames));
  String end(ImageRound r, int gi) =>
      formatTime(schedule.gameEndMin(r.round, gi, nGames));
}

/// 누적표 한 장 + 라운드마다 한 장. 한 장씩 차례로 만든다.
Future<List<AnchigiShot>> renderAnchigiImages(AnchigiImageData d) async {
  final logo = await loadBrandLogo();
  return [
    (
      label: t('ag_img_table'),
      name: '${d.fileBase}-table',
      png: await _png(_table(d, logo)),
    ),
    for (final r in d.rounds)
      (
        label: '${r.round}R',
        name: '${d.fileBase}-${r.round}R',
        png: await _png(_round(d, r, logo)),
      ),
  ];
}

const double _w = 1080, _m = 40, _headH = 176;
const Color _stripe = kAgStripe, _line = kAgLine;
const Color _faint = Color(0xFFB5A297);
const Color _ok = Color(0xFF00796B);
const Color _needBg = Color(0xFFFFF3E0);
const Color _dark = NurungjiColors.dark, _brown = NurungjiColors.brown;
const Color _need = NurungjiColors.urgentInk;

const _w500 = FontWeight.w500, _w600 = FontWeight.w600;
const _w700 = FontWeight.w700, _w800 = FontWeight.w800;

typedef _Page = ({double w, double h, void Function(Canvas) paint});

Future<Uint8List> _png(_Page p) async {
  // 확대해도 글자가 안 뭉개지게 1.5배. 넓이는 메모리, 한 변은 폰 GPU 텍스처 한도(8192) 안쪽으로.
  final k = [
    1.5,
    math.sqrt(12e6 / (p.w * p.h)),
    8192 / math.max(p.w, p.h),
  ].reduce(math.min);
  final rec = ui.PictureRecorder();
  final c = Canvas(rec)..scale(k);
  c.drawRect(Rect.fromLTWH(0, 0, p.w, p.h), Paint()..color = NurungjiColors.bg);
  p.paint(c);
  final pic = rec.endRecording();
  final img = await pic.toImage((p.w * k).round(), (p.h * k).round());
  final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  pic.dispose();
  if (bytes == null) throw StateError('png');
  return bytes.buffer.asUint8List();
}

// ── 그리기 도구 ───────────────────────────────────────────────────

double _width(String s, double px, FontWeight wt) =>
    cardMeasure(s, cardStyle(px, wt, _dark));

/// 가운데 기준([y])으로 한 줄. [max] 를 넘으면 [min] 까지 줄이고 그래도 넘치면 …
void _text(
  Canvas c,
  String s,
  double x,
  double y,
  double px,
  FontWeight wt,
  Color color, {
  TextAlign align = TextAlign.left,
  double? max,
  double? min,
}) {
  if (max != null) {
    while (px > (min ?? px) && _width(s, px, wt) > max) {
      px--;
    }
    s = cardEllip(s, cardStyle(px, wt, color), max);
  }
  cardText(c, s, cardStyle(px, wt, color), x, y, align: align, middle: true);
}

void _box(
  Canvas c,
  Rect r,
  double radius, {
  Color? fill,
  Color? stroke,
  double lw = 2,
}) {
  final rr = RRect.fromRectAndRadius(
    r,
    Radius.circular(math.min(radius, r.shortestSide / 2)),
  );
  if (fill != null) c.drawRRect(rr, Paint()..color = fill);
  if (stroke != null) {
    c.drawRRect(
      rr,
      Paint()
        ..color = stroke
        ..style = PaintingStyle.stroke
        ..strokeWidth = lw,
    );
  }
}

/// 이름들을 ' · ' 로 이어 폭에 맞춰 여러 줄로.
List<String> _wrap(List<String> items, double max, double px, FontWeight wt) {
  final lines = <String>[];
  var cur = '';
  for (final it in items) {
    final next = cur.isEmpty ? it : '$cur · $it';
    if (cur.isNotEmpty && _width(next, px, wt) > max) {
      lines.add(cur);
      cur = it;
    } else {
      cur = next;
    }
  }
  if (cur.isNotEmpty) lines.add(cur);
  return lines;
}

String _chipName(String pos) => t('ag_posx_$pos');

void _chip(
  Canvas c,
  String pos,
  Offset center,
  double w,
  double h,
  double px,
  double radius,
) {
  final col = agPosColor(pos);
  _box(
    c,
    Rect.fromCenter(center: center, width: w, height: h),
    radius,
    fill: col.fill,
  );
  _text(
    c,
    _chipName(pos),
    center.dx,
    center.dy,
    px,
    _w700,
    col.onFill,
    align: TextAlign.center,
    max: w - 10,
    min: 14,
  );
}

/// 머리: 작은 줄(날짜 · 시간 · 인원) + 제목 + 오른쪽 알약.
void _head(
  Canvas c,
  double w,
  String sub,
  String title,
  List<(String, Color)> pills,
) {
  _text(c, sub, _m, 58, 30, _w500, _brown, max: w - _m * 2, min: 22);
  _text(c, title, _m, 118, 58, _w800, _dark);
  var right = w - _m;
  for (final (s, bg) in pills) {
    final pw = _width(s, 26, _w700) + 48;
    _box(c, Rect.fromLTWH(right - pw, 89, pw, 54), 27, fill: bg);
    _text(
      c,
      s,
      right - pw / 2,
      116,
      26,
      _w700,
      Colors.white,
      align: TextAlign.center,
    );
    right -= pw + 12;
  }
}

void _brand(Canvas c, double right, double cy, ui.Image? logo) {
  final s = t('ag_img_brand');
  _text(c, s, right, cy, 26, _w700, _brown, align: TextAlign.right);
  if (logo == null) return;
  c.drawImageRect(
    logo,
    Rect.fromLTWH(0, 0, logo.width.toDouble(), logo.height.toDouble()),
    Rect.fromLTWH(right - _width(s, 26, _w700) - 48, cy - 20, 40, 40),
    Paint()..filterQuality = FilterQuality.medium,
  );
}

String _subline(
  AnchigiImageData d,
  String sport,
  String from,
  String to,
  List<String> tail,
) {
  final sp = t('ag_sport_$sport');
  return [
    d.day,
    // 날짜 이름에 이미 '6인제'가 들어 있으면 두 번 쓰지 않는다
    if (!d.day.contains(sp)) sp,
    '$from–$to',
    ...tail,
  ].where((x) => x.isNotEmpty).join('  ·  ');
}

String _people(int n) => tf('ag_img_people', {'n': '$n'});

// ── 누적표 ────────────────────────────────────────────────────────

/// 누적표 한 줄. 그림과 기록 탭이 같이 쓴다. [late] 는 늦게 온 사람의 첫 경기('2-1~').
typedef TableRowData = ({
  SummaryRow r,
  String main,
  int rank,
  String late,
  String detail,
});

(AnchigiSummary, List<TableRowData>) anchigiTableRows(
  List<ImageRound> rounds,
  List<AnchigiPlayer> players,
) {
  final sum = summarizeRounds(rounds, [
    for (final p in players) PlayerRef(id: p.id, name: p.name),
  ]);
  final byId = {for (final p in players) p.id: p};
  // 같은 자리끼리 모이게 — 주 자리 순(어디든은 맨 뒤), 같은 자리 안에서는 명단 순
  final sport = rounds.last.sport;
  final order = sport == 'v6'
      ? const ['S', 'OH', 'OP', 'MB', 'Li']
      : posOfSport(sport);
  final rows = [
    for (var i = 0; i < sum.rows.length; i++)
      () {
        final r = sum.rows[i], p = byId[r.id];
        final main = p == null || p.isFlex ? '' : (p.mainPos ?? '');
        final at = order.indexOf(main);
        // 많이 선 자리부터. 같은 횟수면 먼저 선 자리가 앞.
        final pos = r.pos.entries.toList();
        final first = {for (var k = 0; k < pos.length; k++) pos[k].key: k};
        pos.sort(
          (a, b) => a.value != b.value
              ? b.value - a.value
              : first[a.key]! - first[b.key]!,
        );
        return (
          r: r,
          main: main,
          rank: (at < 0 ? 99 : at) * 1000 + i,
          late: r.from > 0
              ? '${sum.cols[r.from].round}-${sum.cols[r.from].game}~'
              : '',
          detail: pos.map((e) => '${_chipName(e.key)} ${e.value}').join(' · '),
        );
      }(),
  ]..sort((a, b) => a.rank - b.rank);
  return (sum, rows);
}

/// 늦게 온 사람은 이름 옆에 첫 경기.
String _rowLabel(TableRowData r) =>
    r.late.isEmpty ? r.r.name : '${r.r.name} (${r.late})';

_Page _table(AnchigiImageData d, ui.Image? logo) {
  final last = d.rounds.last, sport = last.sport;
  final (sum, rows) = anchigiTableRows(d.rounds, d.players);

  double widest(Iterable<String> v, String title, double px, FontWeight wt) =>
      v.map((s) => _width(s, px, wt)).fold(_width(title, 26, _w700), math.max);

  final n = sum.cols.length;
  var nameW =
      math.min(360.0, widest(rows.map(_rowLabel), t('ag_th_name'), 30, _w700)) +
      56;
  final detW =
      widest(rows.map((r) => r.detail), t('ag_img_detail'), 26, _w500) + 48;
  const mainW = 100.0, numW = 84.0, gap = 20.0;
  final fixed = nameW + mainW + numW * 2 + gap * 2 + detW;
  final w = math.max(_w, fixed + 84 * n + _m * 2);
  // 경기가 적으면 남는 폭을 경기 칸이 나눠 갖는다(칸이 너무 벌어지면 나머지는 이름 칸으로)
  final colW = math.min(150.0, (w - _m * 2 - fixed) / n);
  nameW += w - _m * 2 - fixed - colW * n;

  const rowH = 60.0, thH = 68.0, y = _headH;
  final tableH = thH + rowH * rows.length;
  final size = commonTeamSize(d.rounds);

  return (
    w: w,
    h: _headH + tableH + 104,
    paint: (c) {
      _head(
        c,
        w,
        _subline(
          d,
          sport,
          d.start(d.rounds.first, 0),
          d.end(last, last.games.length - 1),
          [
            tf('ag_img_games', {'n': '$n'}),
            _people(rows.length),
          ],
        ),
        t('ag_img_table_title'),
        [
          if (size > 0) (tf('ag_img_team_size', {'n': '$size'}), _dark),
          if (n > 1 && sum.restTwice == 0) (t('ag_img_no_rest2'), _ok),
        ],
      );

      final area = Rect.fromLTWH(_m, y, w - _m * 2, tableH);
      final xMain = _m + nameW, xPlay = xMain + mainW, xBench = xPlay + numW;
      final xG = xBench + numW + gap, xDet = xG + colW * n + gap;
      void mid(
        String s,
        double x,
        double cy,
        double px,
        FontWeight wt,
        Color color, {
        double? max,
        double? min,
      }) => _text(
        c,
        s,
        x,
        cy,
        px,
        wt,
        color,
        align: TextAlign.center,
        max: max,
        min: min,
      );

      c.save();
      c.clipRRect(RRect.fromRectAndRadius(area, const Radius.circular(24)));
      c.drawRect(area, Paint()..color = Colors.white);
      c.drawRect(Rect.fromLTWH(_m, y, area.width, thH), Paint()..color = _dark);
      const hy = y + thH / 2;
      _text(c, t('ag_th_name'), _m + 28, hy, 26, _w700, Colors.white);
      mid(t('ag_tier_main'), xMain + mainW / 2, hy, 26, _w700, Colors.white);
      mid(
        t('ag_th_play'),
        xPlay + numW / 2,
        hy,
        26,
        _w700,
        Colors.white,
        max: numW - 6,
        min: 18,
      );
      mid(
        t('ag_th_bench'),
        xBench + numW / 2,
        hy,
        26,
        _w700,
        Colors.white,
        max: numW - 6,
        min: 18,
      );
      for (var i = 0; i < n; i++) {
        final col = sum.cols[i];
        mid(
          '${col.round}-${col.game}',
          xG + colW * (i + .5),
          hy,
          26,
          _w600,
          Colors.white,
        );
      }
      _text(c, t('ag_img_detail'), xDet, hy, 26, _w700, Colors.white);

      for (var ri = 0; ri < rows.length; ri++) {
        final row = rows[ri], ry = y + thH + rowH * ri, cy = ry + rowH / 2;
        if (ri.isOdd) {
          c.drawRect(
            Rect.fromLTWH(_m, ry, area.width, rowH),
            Paint()..color = _stripe,
          );
        }
        _text(
          c,
          _rowLabel(row),
          _m + 28,
          cy,
          30,
          _w700,
          _dark,
          max: nameW - 40,
          min: 22,
        );
        if (row.main.isNotEmpty) {
          _chip(c, row.main, Offset(xMain + mainW / 2, cy), 72, 38, 24, 19);
        } else {
          mid(
            t('ag_flex_badge'),
            xMain + mainW / 2,
            cy,
            22,
            _w500,
            _brown,
            max: mainW - 8,
            min: 16,
          );
        }
        mid('${row.r.play}', xPlay + numW / 2, cy, 32, _w800, _dark);
        mid('${row.r.bench}', xBench + numW / 2, cy, 28, _w500, _brown);
        for (var i = 0; i < n; i++) {
          final v = row.r.cells[i], cx = xG + colW * (i + .5);
          if (v.isEmpty) {
            mid('—', cx, cy, 25, _w500, _faint);
          } else if (v == kRestCell) {
            mid(
              t('ag_img_rest'),
              cx,
              cy,
              25,
              _w500,
              _brown,
              max: colW - 6,
              min: 16,
            );
          } else {
            _chip(c, v, Offset(cx, cy), 72, 40, 25, 12);
          }
        }
        _text(c, row.detail, xDet, cy, 26, _w500, _brown);
      }
      // 라운드가 바뀌는 자리에 세로줄
      for (var i = 1; i < n; i++) {
        if (sum.cols[i].game != 1) continue;
        c.drawRect(
          Rect.fromLTWH(xG + colW * i - 1, y + thH, 2, tableH - thH),
          Paint()..color = _line,
        );
      }
      c.restore();
      _box(c, area, 24, stroke: _dark, lw: 3);

      final fy = y + tableH + 54;
      _text(
        c,
        tf('ag_img_pairs', {
          'a': '${sum.pairs.made}',
          'b': '${sum.pairs.all}',
          'c': '${sum.pairs.top}',
          'd': '${sum.pairs.topPairs}',
        }),
        _m,
        fy,
        25,
        _w500,
        _brown,
        max: w - _m * 2 - 300,
        min: 18,
      );
      _brand(c, w - _m, fy, logo);
    },
  );
}

// ── 라운드 배치 ───────────────────────────────────────────────────

const double _cellH = 154, _cellGap = 12, _pad = 22, _labelH = 68;
const double _netH = 38, _offH = 62, _titleH = 74, _lineH = 40;

typedef _Side = ({
  String name,
  List<List<CourtCell>> rows,
  List<SlotAssign> off,
  List<PlayerRef>? core,
  int n,
  double h,
});

_Side _side(GameResult g, int i, String sport) {
  final l = anchigiCourtRows(g, i, top: i == 0, sport: sport);
  final name = i < g.names.length ? g.names[i] : '?';
  final ci = kTeamName.indexOf(name), cores = g.cores;
  return (
    name: name,
    rows: l.rows,
    off: l.off,
    core: cores == null || ci < 0 || ci >= cores.length ? null : cores[ci],
    n: g.teams[i].where((x) => !x.empty).length,
    h: _labelH + l.rows.length * (_cellH + _cellGap) + l.off.length * _offH,
  );
}

/// 한 사람 칸: 존 → 이름 → 자리. '오스틴(Austin)' 은 괄호 안을 아랫줄 작은 글씨로.
void _cell(
  Canvas c,
  double x,
  double y,
  double w,
  SlotAssign pl,
  bool borrowed,
) {
  final cx = x + w / 2, max = w - 16;
  void mid(
    String s,
    double cy,
    double px,
    FontWeight wt,
    Color col,
    double min,
  ) => _text(
    c,
    s,
    cx,
    cy,
    px,
    wt,
    col,
    align: TextAlign.center,
    max: max,
    min: min,
  );
  _box(
    c,
    Rect.fromLTWH(x, y, w, _cellH),
    16,
    fill: pl.empty ? _needBg : Colors.white,
    stroke: pl.empty ? _need : _line,
  );
  mid(
    '${anchigiSeatLabel(pl)}${borrowed ? ' · ${t('ag_borrowed')}' : ''}',
    y + 24,
    22,
    _w500,
    _brown,
    16,
  );
  if (pl.empty) {
    mid('(${t('ag_need_label')})', y + 71, 34, _w800, _need, 20);
  } else {
    final m = RegExp(r'^(.+?)\s*(\([^()]+\))$').firstMatch(pl.name);
    if (m != null) {
      mid(m[1]!, y + 60, 37, _w800, _dark, 22);
      mid(m[2]!, y + 94, 20, _w500, _brown, 14);
    } else {
      mid(pl.name, y + 71, 42, _w800, _dark, 22);
    }
  }
  _chip(c, pl.pos, Offset(cx, y + _cellH - 25), 84, 34, 23, 17);
}

void _drawSide(Canvas c, _Side s, double y, bool top) {
  const x0 = _m + _pad, x1 = _w - _m - _pad;
  void label(double ly) {
    final name = '${t('ag_team_word')} ${s.name}';
    final w = _width(name, 26, _w800) + 44;
    _box(c, Rect.fromLTWH(x0, ly, w, 48), 14, fill: _dark);
    _text(
      c,
      name,
      x0 + w / 2,
      ly + 24,
      26,
      _w800,
      Colors.white,
      align: TextAlign.center,
    );
    _text(
      c,
      _people(s.n),
      x1,
      ly + 24,
      26,
      _w500,
      _brown,
      align: TextAlign.right,
    );
  }

  if (top) {
    label(y);
    y += _labelH;
  }
  for (final r in s.rows) {
    final cw = (x1 - x0 - _cellGap * (r.length - 1)) / r.length;
    for (var i = 0; i < r.length; i++) {
      final pl = r[i].pl;
      if (pl == null) continue;
      final borrowed =
          !pl.empty && s.core != null && !s.core!.any((x) => x.id == pl.id);
      _cell(c, x0 + i * (cw + _cellGap), y, cw, pl, borrowed);
    }
    y += _cellH + _cellGap;
  }
  // 코트 밖에서 교대하는 자리(6인제 리베로)
  for (final pl in s.off) {
    const h = _offH - _cellGap;
    _box(
      c,
      Rect.fromLTWH(x0, y, x1 - x0, h),
      14,
      fill: pl.empty ? _needBg : Colors.white,
      stroke: pl.empty ? _need : _line,
    );
    final cy = y + h / 2;
    _chip(c, pl.pos, Offset(x0 + 58, cy), 84, 34, 23, 17);
    _text(
      c,
      pl.empty ? '(${t('ag_need_label')})' : pl.name,
      x0 + 116,
      cy,
      32,
      _w800,
      pl.empty ? _need : _dark,
      max: 440,
      min: 22,
    );
    _text(
      c,
      t('ag_team_swap'),
      x1 - 18,
      cy,
      23,
      _w500,
      _brown,
      align: TextAlign.right,
      max: 380,
      min: 16,
    );
    y += _offH;
  }
  if (!top) label(y + _labelH - 48 - _cellGap);
}

_Page _round(AnchigiImageData d, ImageRound r, ui.Image? logo) {
  const notesW = _w - _m * 2 - 90;
  List<String> names(List<PlayerRef> l) =>
      _wrap([for (final p in l) p.name], notesW, 27, _w500);
  final games = [
    for (final g in r.games)
      () {
        final sides = (_side(g, 0, r.sport), _side(g, 1, r.sport));
        final notes = [
          (
            t('ag_bench_label'),
            g.bench.isEmpty ? [t('ag_bench_none')] : names(g.bench),
          ),
          for (final (label, who) in absentGroups(g)) (label, names(who)),
        ];
        final lines = notes.fold(0, (n, x) => n + x.$2.length);
        final courtH = _pad * 2 - _cellGap + sides.$1.h + _netH + sides.$2.h;
        return (
          g: g,
          sides: sides,
          notes: notes,
          courtH: courtH,
          h: _titleH + courtH + 16 + lines * _lineH + 36,
        );
      }(),
  ];
  final size = commonTeamSize([r]);
  final people = summarizeRounds([r], const []).rows.length;

  return (
    w: _w,
    h: games.fold(_headH, (n, x) => n + x.h) + 72,
    paint: (c) {
      _head(
        c,
        _w,
        _subline(d, r.sport, d.start(r, 0), d.end(r, r.games.length - 1), [
          _people(people),
        ]),
        tf('ag_img_round_title', {'n': '${r.round}'}),
        [
          if (size > 0) (tf('ag_img_team_size', {'n': '$size'}), _dark),
        ],
      );
      var y = _headH;
      for (var gi = 0; gi < games.length; gi++) {
        final g = games[gi];
        final title = tf('ag_img_game', {'n': '${gi + 1}'});
        _text(c, title, _m, y + 36, 40, _w800, _dark);
        var tx = _m + _width(title, 40, _w800) + 18;
        final time = '${d.start(r, gi)}–${d.end(r, gi)}';
        _text(c, time, tx, y + 37, 32, _w600, _brown);
        tx += _width(time, 32, _w600) + 18;
        if (g.g.kind.isNotEmpty) {
          _text(c, t('ag_gk_${g.g.kind}'), tx, y + 37, 30, _w700, _need);
        }
        y += _titleH;
        _box(
          c,
          Rect.fromLTWH(_m, y, _w - _m * 2, g.courtH),
          28,
          fill: NurungjiColors.light,
          stroke: _dark,
          lw: 3,
        );
        _drawSide(c, g.sides.$1, y + _pad, true);
        final netTop = y + _pad + g.sides.$1.h - _cellGap;
        final ny = netTop + (_netH + _cellGap) / 2;
        final net = Paint()
          ..color = _dark
          ..strokeWidth = 7;
        for (var x = _m + 14; x < _w - _m - 14; x += 29) {
          c.drawLine(
            Offset(x, ny),
            Offset(math.min(x + 18, _w - _m - 14), ny),
            net,
          );
        }
        _drawSide(c, g.sides.$2, netTop + _cellGap + _netH, false);
        y += g.courtH + 16;
        for (final (label, lines) in g.notes) {
          _text(
            c,
            label,
            _m + 6,
            y + _lineH / 2,
            27,
            _w800,
            _dark,
            max: 78,
            min: 18,
          );
          for (final line in lines) {
            _text(
              c,
              line,
              _m + 90,
              y + _lineH / 2,
              27,
              _w500,
              _brown,
              max: notesW,
              min: 20,
            );
            y += _lineH;
          }
        }
        y += 36;
      }
      _brand(c, _w - _m, y + 20, logo);
    },
  );
}
