// anchigi_constants.dart — 안치기 상수/템플릿/가중치 테이블.
// 원본 anchigi.html(Vanilla JS)의 POS/FIT/TEMPLATES/FEEL을 그대로 옮김.
// 값이 바뀌면 배치 결과가 달라지므로 원본과 1:1로 유지할 것.

/// 종목. v6=6인제(로테이션·대각), v9=9인제(자리 고정 3×3).
const List<String> kSports = ['v6', 'v9'];

/// 종목별 자리 코드. 순서 의미 있음(slotCost의 `자리 수 - nOpt` 계산에 쓰임).
const Map<String, List<String>> kPosBySport = {
  'v6': ['S', 'OP', 'OH', 'MB', 'Li'],
  // 9인제는 포메이션마다 자리 이름이 달라(앞속공·빽속공·앞차·빽차…),
  // 명단에서는 역할 6종만 고르고 구체적인 자리는 코트에만 표시한다.
  'v9': ['S9', 'QK', 'L9', 'R9', 'CH', 'BK'],
};

/// 6인제 자리. 기존 호출부 호환용 별칭.
const List<String> kPos = ['S', 'OP', 'OH', 'MB', 'Li'];

/// 두 종목 자리를 합친 목록. 기록(stat)은 이 키로 한 벌만 쌓는다.
const List<String> kAllPos = [
  'S',
  'OP',
  'OH',
  'MB',
  'Li',
  'S9',
  'QK',
  'L9',
  'R9',
  'CH',
  'BK',
];

/// 6인제 전술. 5-1은 세터 한 명, 6-2는 세터 둘(전위 세터는 라이트 자리).
const List<String> kTactics = ['5-1', '6-2'];

/// 경기 종류: '' 혼성 · 'm' 남자겜 · 'f' 여자겜. 칩을 누르면 이 순서로 돈다.
const List<String> kGameKinds = ['', 'm', 'f'];

/// 일괄 추가에서 알아듣는 포지션 말 → 자리 키(두 종목 다 있는 말은 둘 다). 웹 BULK_POS 와 같음.
const Map<String, List<String>> kBulkPos = {
  '세터': ['S9', 'S'],
  'S': ['S9', 'S'],
  '속공': ['QK'],
  '레프트': ['L9', 'OH'],
  '라이트': ['R9', 'OP'],
  '차': ['CH'],
  '앞차': ['CH'],
  '빽차': ['CH'],
  '백': ['BK'],
  '수비': ['BK'],
  'OH': ['OH'],
  'OP': ['OP'],
  'MB': ['MB'],
  '센터': ['MB'],
  'LI': ['Li'],
  'LIB': ['Li'],
  '리베로': ['Li'],
};

List<String> posOfSport(String sport) =>
    kPosBySport[sport] ?? kPosBySport['v6']!;

/// 티어: 주(main) / 가능(sub) / 도전(want).
const List<String> kTiers = ['main', 'sub', 'want'];

/// 적합도 점수. 키가 없으면 0(=불가/도전).
const Map<String, int> kFit = {'main': 2, 'sub': 1, 'want': 0};

/// 코트의 자리 하나.
///  - [role]  명단에서 고르는 역량 키. 이게 맞아야 그 자리에 설 수 있다.
///  - [zone]  6인제 존(1~6). 로테이션이 있어 역할이 아니라 존으로 선다.
///  - [label] 9인제(와 6-2의 전위 세터)처럼 자리에 고유한 이름이 있을 때의 i18n 키.
///  - [off]   코트 밖에서 교대하는 자리(6인제 리베로).
class SeatSlot {
  final String role;
  final int zone;
  final String label;
  final bool off;

  const SeatSlot(this.role, {this.zone = 0, this.label = '', this.off = false});
}

/// 팀 구성. 6인제는 전술(5-1 · 6-2)로, 9인제는 속공 수로 갈린다.
class AnchigiTemplate {
  final String id;
  final String sport;

  /// 6인제 전술('5-1'|'6-2'). 9인제는 빈 문자열.
  final String tactic;

  final int size;
  final String labelKey;
  final String descKey;
  final List<SeatSlot> slots;

  /// 9인제 줄 인원(앞줄부터). 6인제는 null.
  final List<int>? rows;

  /// 포메이션에 따라붙는 수비 전환 메모의 i18n 키.
  final String noteKey;

  const AnchigiTemplate({
    required this.id,
    this.sport = 'v6',
    this.tactic = '',
    required this.size,
    required this.labelKey,
    required this.descKey,
    required this.slots,
    this.rows,
    this.noteKey = '',
  });
}

const List<AnchigiTemplate> kTemplates = [
  // 5-1 — 세터 한 명이 여섯 자리를 다 돈다.
  AnchigiTemplate(
    id: 'mb2',
    tactic: '5-1',
    size: 6,
    labelKey: 'ag_tpl_mb2',
    descKey: 'ag_tpl_mb2_desc',
    slots: [
      SeatSlot('S', zone: 1),
      SeatSlot('OP', zone: 4),
      SeatSlot('OH', zone: 2),
      SeatSlot('OH', zone: 5),
      SeatSlot('MB', zone: 3),
      SeatSlot('MB', zone: 6),
    ],
  ),
  AnchigiTemplate(
    id: 'mb1li',
    tactic: '5-1',
    size: 6,
    labelKey: 'ag_tpl_mb1li',
    descKey: 'ag_tpl_mb1li_desc',
    slots: [
      SeatSlot('S', zone: 1),
      SeatSlot('OP', zone: 4),
      SeatSlot('OH', zone: 2),
      SeatSlot('OH', zone: 5),
      SeatSlot('MB', zone: 3),
      SeatSlot('Li', zone: 6),
    ],
  ),
  AnchigiTemplate(
    id: 'mb2li',
    tactic: '5-1',
    size: 7,
    labelKey: 'ag_tpl_mb2li',
    descKey: 'ag_tpl_mb2li_desc',
    slots: [
      SeatSlot('S', zone: 1),
      SeatSlot('OP', zone: 4),
      SeatSlot('OH', zone: 2),
      SeatSlot('OH', zone: 5),
      SeatSlot('MB', zone: 3),
      SeatSlot('MB', zone: 6),
      SeatSlot('Li', off: true),
    ],
  ),
  // 6-2 — 세터 둘. 후위 세터가 토스하고, 전위 세터는 라이트 자리에서 공격한다.
  AnchigiTemplate(
    id: 'mb2x62',
    tactic: '6-2',
    size: 6,
    labelKey: 'ag_tpl_mb2',
    descKey: 'ag_tpl_mb2_desc',
    slots: [
      SeatSlot('S', zone: 1),
      SeatSlot('S', zone: 4, label: 'ag_seat_s_front'),
      SeatSlot('OH', zone: 2),
      SeatSlot('OH', zone: 5),
      SeatSlot('MB', zone: 3),
      SeatSlot('MB', zone: 6),
    ],
  ),
  AnchigiTemplate(
    id: 'mb1lix62',
    tactic: '6-2',
    size: 6,
    labelKey: 'ag_tpl_mb1li',
    descKey: 'ag_tpl_mb1li_desc',
    slots: [
      SeatSlot('S', zone: 1),
      SeatSlot('S', zone: 4, label: 'ag_seat_s_front'),
      SeatSlot('OH', zone: 2),
      SeatSlot('OH', zone: 5),
      SeatSlot('MB', zone: 3),
      SeatSlot('Li', zone: 6),
    ],
  ),
  AnchigiTemplate(
    id: 'mb2lix62',
    tactic: '6-2',
    size: 7,
    labelKey: 'ag_tpl_mb2li',
    descKey: 'ag_tpl_mb2li_desc',
    slots: [
      SeatSlot('S', zone: 1),
      SeatSlot('S', zone: 4, label: 'ag_seat_s_front'),
      SeatSlot('OH', zone: 2),
      SeatSlot('OH', zone: 5),
      SeatSlot('MB', zone: 3),
      SeatSlot('MB', zone: 6),
      SeatSlot('Li', off: true),
    ],
  ),

  // 9인제 — 로테이션이 없다. 속공을 몇 명 두느냐로 리시브 줄이 갈린다.
  // rows 는 앞줄(네트 쪽)부터의 인원이고, slots 는 그 순서대로 나열한다.
  AnchigiTemplate(
    id: 'v9q1',
    sport: 'v9',
    size: 9,
    labelKey: 'ag_tpl_q1',
    descKey: 'ag_tpl_q1_desc',
    rows: [2, 4, 3],
    slots: [
      SeatSlot('QK', label: 'ag_seat_qk'),
      SeatSlot('S9', label: 'ag_seat_s9'),
      SeatSlot('L9', label: 'ag_seat_l9'),
      SeatSlot('CH', label: 'ag_seat_fch'),
      SeatSlot('CH', label: 'ag_seat_bch'),
      SeatSlot('R9', label: 'ag_seat_r9'),
      SeatSlot('BK', label: 'ag_seat_lb'),
      SeatSlot('BK', label: 'ag_seat_cb'),
      SeatSlot('BK', label: 'ag_seat_rb'),
    ],
  ),
  AnchigiTemplate(
    id: 'v9q2',
    sport: 'v9',
    size: 9,
    labelKey: 'ag_tpl_q2',
    descKey: 'ag_tpl_q2_desc',
    rows: [3, 4, 2],
    noteKey: 'ag_note_q2',
    slots: [
      SeatSlot('QK', label: 'ag_seat_fqk'),
      SeatSlot('S9', label: 'ag_seat_s9'),
      SeatSlot('QK', label: 'ag_seat_bqk'),
      SeatSlot('L9', label: 'ag_seat_l9'),
      SeatSlot('CH', label: 'ag_seat_fch'),
      SeatSlot('CH', label: 'ag_seat_bch'),
      SeatSlot('R9', label: 'ag_seat_r9'),
      SeatSlot('BK', label: 'ag_seat_lb'),
      SeatSlot('BK', label: 'ag_seat_cb2'),
    ],
  ),
  AnchigiTemplate(
    id: 'v9q3',
    sport: 'v9',
    size: 9,
    labelKey: 'ag_tpl_q3',
    descKey: 'ag_tpl_q3_desc',
    rows: [4, 3, 2],
    noteKey: 'ag_note_q3',
    slots: [
      SeatSlot('QK', label: 'ag_seat_qb'),
      SeatSlot('QK', label: 'ag_seat_qa'),
      SeatSlot('S9', label: 'ag_seat_s9'),
      SeatSlot('QK', label: 'ag_seat_b'),
      SeatSlot('L9', label: 'ag_seat_l9'),
      SeatSlot('CH', label: 'ag_seat_ch'),
      SeatSlot('R9', label: 'ag_seat_r9'),
      SeatSlot('BK', label: 'ag_seat_lb'),
      SeatSlot('BK', label: 'ag_seat_rb'),
    ],
  ),
];

/// 9인제 자유 편성에서 고를 수 있는 팀 인원의 최소 · 최대. 9 면 포메이션 그대로.
const int kTeamSizeMin = 2;
const int kTeamSizeMax = 9;

/// 팀 인원을 2~8명으로 줄였을 때의 구성. '/' 로 줄(앞 · 가운데 · 뒤)을 가른다.
///   S 세터 · Q 속공 · L 레프트 · C 차 · R 라이트 · B 백
/// 한 구성만 두면 거기 없는 자리의 사람(예: 백만 하는 사람)이 하루 종일 쉰다.
/// 인원마다 여러 개를 두고, 경기마다 출전이 고르게 되는 쪽을 솔버가 고르게 한다. (웹과 같음)
const Map<int, List<String>> _smallKeys = {
  2: ['S/L', 'S/R', 'S/C', 'S/B', 'Q/B', 'L/B', 'R/B', 'C/B'],
  3: ['S/LR', 'QS/B', 'S/L/B', 'S/R/B', 'S/C/B', 'Q/L/B', 'LR/B', 'Q/C/B'],
  4: [
    'QS/LR',
    'S/LR/B',
    'QS/C/B',
    'QS/L/B',
    'QS/R/B',
    'S/LC/B',
    'S/CR/B',
    'S/L/BB',
  ],
  5: ['QS/LR/B', 'S/LCR/B', 'QS/LC/B', 'QS/CR/B', 'S/LR/BB', 'QS/C/BB'],
  6: ['QS/LCR/B', 'QS/LR/BB', 'S/LCR/BB', 'QSQ/LR/B'],
  7: ['QS/LCR/BB', 'QSQ/LCR/B', 'QS/LCCR/B', 'QS/LR/BBB'],
  8: ['QS/LCCR/BB', 'QSQ/LCR/BB', 'QS/LCR/BBB', 'QQSQ/LCR/B'],
};

const Map<String, SeatSlot> _smallSeats = {
  'S': SeatSlot('S9', label: 'ag_seat_s9'),
  'Q': SeatSlot('QK', label: 'ag_seat_qk'),
  'L': SeatSlot('L9', label: 'ag_seat_l9'),
  'C': SeatSlot('CH', label: 'ag_seat_ch'),
  'R': SeatSlot('R9', label: 'ag_seat_r9'),
  'B': SeatSlot('BK', label: 'ag_seat_bk'),
};

final List<AnchigiTemplate> kSmallTemplates = [
  for (final e in _smallKeys.entries)
    for (final k in e.value)
      AnchigiTemplate(
        id: 'v9s:$k',
        sport: 'v9',
        size: e.key,
        labelKey: '',
        descKey: '',
        rows: [for (final row in k.split('/')) row.length],
        slots: [
          for (final c in k.replaceAll('/', '').split('')) _smallSeats[c]!,
        ],
      ),
];

AnchigiTemplate? templateById(String id) {
  for (final t in kTemplates.followedBy(kSmallTemplates)) {
    if (t.id == id) return t;
  }
  return null;
}

/// 이 종목(6인제는 전술까지)에 맞는 구성.
List<AnchigiTemplate> templatesOfSport(String sport, [String tactic = '5-1']) =>
    kTemplates
        .where((t) => t.sport == sport && (sport != 'v6' || t.tactic == tactic))
        .toList();

/// 배치 우선순위별 가중치. flex는 팀당 허용되는 비주(non-main) 슬롯 기본값.
class PrioWeights {
  final int flex;
  final double fitW;
  final double varietyW;
  final double newBonus;
  final double playW;
  final double balanceW;

  /// 같은 팀으로 많이 뛴 짝을 또 묶는 비용(한 짝 · 한 경기당).
  final double mateW;

  const PrioWeights({
    required this.flex,
    required this.fitW,
    required this.varietyW,
    required this.newBonus,
    required this.playW,
    required this.balanceW,
    required this.mateW,
  });
}

const List<String> kPrios = ['custom', 'variety'];

const Map<String, PrioWeights> kPrio = {
  // 맞춘 자리 우선 — 고정(📌)과 각자 고른 주 자리를 지키는 쪽.
  'custom': PrioWeights(
    flex: 1,
    fitW: 2.4,
    varietyW: 0.7,
    newBonus: 0.5,
    playW: 4.0,
    balanceW: 6.0,
    mateW: 0.6,
  ),
  // 다양성 우선 — 안 해본 자리를 먼저. 고정은 여기서도 그대로 지킨다.
  'variety': PrioWeights(
    flex: 3,
    fitW: 0.7,
    varietyW: 2.6,
    newBonus: 4.0,
    playW: 1.0,
    balanceW: 2.0,
    // 다양성 우선은 자리뿐 아니라 같이 뛰는 사람도 섞는다.
    mateW: 1.6,
  ),
};

PrioWeights prioOf(String prio) => kPrio[prio] ?? kPrio['custom']!;

/// 예전 게임 성격 4단계 → (우선순위, 실험 자리). 저장본 마이그레이션용.
const Map<String, (String, int)> kFeelToPrio = {
  'comp': ('custom', 0),
  'real': ('custom', 1),
  'mix': ('variety', 2),
  'exp': ('variety', 5),
};

/// 예산 완화 상한. 9인제 팀 인원(9)까지 열릴 수 있다.
const int kMaxBudget = 9;

/// 고정(📌)한 사람을 그 자리에 앉히는 값. 대기로 밀리지 않을 만큼 커야 한다.
const double kPinSlotBonus = 9.0;

/// 직전 경기에 대기한 사람을 또 대기시키는 벌점(연속 대기 방지).
const double kBenchStreakPenalty = 9.0;

/// 직전 경기를 쉰 사람을 자리 후보 앞쪽으로 당기는 값. 끝난 배치를 비교만 해선
/// 뽑아 본 후보 안에 연속 대기 없는 배치가 없을 때가 많아, 고를 때부터 민다. (웹과 같음)
const double kBenchStreakSlotBonus = 9.0;

/// 사람이 없어 비워 둔 자리 하나당 비용. 채울 수 있으면 반드시 채우게 한다.
const double kEmptySlotCost = 40.0;

/// 일찍 가는 사람은 슬롯 비용을 깎아(우선 출전) 대기 비용은 올린다(대기 회피).
const double kEarlySlotBonus = 5.0;
const double kEarlyBenchPenalty = 10.0;

/// ☕ 첫 경기 쉬기를 고른 사람을 그 경기에 넣는 비용. 빈자리(kEmptySlotCost)보다는
/// 작아서, 그 사람 없이는 자리가 빌 때만 들어간다.
const double kRestFirstCost = 30.0;

/// 신청 포지션 다 해보기: 신청한(주 · 가능) 자리 중 그날 아직 안 서 본 자리에 앉히는 값.
/// 어떤 가중치보다 커서, 그 자리를 볼 기회가 있으면 거의 언제나 그 사람이 들어간다.
/// 한 번 서고 나면 사라지므로 같은 사람이 계속 그 자리를 차지하지는 않는다.
const double kTryAllBonus = 45.0;

/// 다 해보기의 A · B · C 에서 쉬는 코어 사람을 데려오는 비용. kTryAllBonus 보다 작아서
/// 안 서 본 자리를 채워 줄 때만 데려온다.
const double kTryBorrowCost = 20.0;

/// 세터 전용 선수가 평균+N 이상 뛰었으면 세터 슬롯 비용에 가중.
const int kSetterOveruseN = 1;

/// ABC 경기 순서: [팀1 코어, 팀2 코어, 차출 풀 코어].
const List<List<int>> kPairs = [
  [0, 1, 2],
  [1, 2, 0],
  [2, 0, 1],
];

const List<String> kTeamName = ['A', 'B', 'C'];

/// 코트 존 렌더링 순서(후위 1·6·5 / 전위 2·3·4).
const List<List<int>> kTopRows = [
  [1, 6, 5],
  [2, 3, 4],
];
