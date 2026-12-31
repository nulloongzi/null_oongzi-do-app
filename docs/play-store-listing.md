# Play 스토어 등록 세트 (누룽지도)

> 텍스트 자산의 뼈대는 v2.0.0 출시 때 쓴 것. 출시 노트는 릴리즈마다 갱신하고,
> 새 기능이 스토어 설명에 빠져 있으면 그때 함께 채운다(안치기가 그렇게 빠져 있었다).
>
> **이 문서의 문안이 정본이고, Play Console 값이 사본이다.** 둘이 어긋나면 콘솔을
> 이 문서에 맞춘다 — 반대가 아니다. 어긋난 것이 발견되면 아래 §1.1 대조표에 남긴다.

Play Console → 앱 → **기본 스토어 등록정보**에 그대로 붙여넣는 자산 모음.
- **업로드용 최종 스샷(카피 오버레이 합성본)**: CI 아티팩트 `nulloongzido-marketing-assets`의
  **`store/` 폴더**(release 서명, 1080×1920, 크림 캔버스+한글 카피). → **그대로 Play 업로드**.
- 카피 없는 순수 앱 스샷 원본(1080×2400)이 필요하면 같은 아티팩트의 `screens/` 폴더.
- 디자인 규격: `docs/design-system.md`(크림 `#FFF8E1` / 옐로 `#FAC710` / 다크 `#4E342E`).
- 카피 오버레이는 `scripts/capture/run_capture.sh`의 `compose_store()`가 자동 생성(나눔고딕Bold).

---

## 1. 텍스트 (붙여넣기용)

### 앱 이름 (최대 30자)
```
누룽지도: 배구 동호회·픽업 지도
```
(대안 24자: `누룽지도 - 배구 동호회 찾기`)

### 간단한 설명 (최대 80자)
- **KO**
```
전국 배구 동호회를 지도 한 눈에. 픽업 게임·도시락·필터로 내 팀 찾기 🏐
```
- **EN**
```
Volleyball clubs across Korea on one map — pickup games, filters & more 🏐
```

### 전체 설명 (최대 4000자)
- **KO**
```
🏐 배구는 하고 싶은데, 어디서 어떻게 시작하지?

누룽지도는 전국 배구 동호회를 '지도 한 눈에' 보여주는 앱이에요.
우리 동네 팀부터 이번 주에 바로 뛸 수 있는 자리까지, 배구 커뮤니티를 가장 쉽게 만나보세요.

■ 지도로 찾기
전국 배구 동호회가 지도 위 마커로. 우리 동네를 눌러 바로 확인.

■ 새 동네 알림
이사하거나 낯선 동네에 머물 때, 근처에 배구팀이 있으면 먼저 알려 드려요. 원하는 사람만 켜는 기능이에요. 이 알림을 위해 앱을 닫았거나 쓰지 않을 때도 위치 데이터를 사용해요. 위치는 휴대폰 안에서만 쓰고 누룽지도 서버로 보내지 않아요.

■ 딱 맞는 팀 필터
지역·요일·대상(남/여/혼성)으로, 게스트 급구·식구 모집 중인 팀만 골라보기.

■ 🍚 여기 자리 있어요?
이번 주에 가서 뛸 수 있는 게스트 급구, 맛보기 환영 팀, 픽업 게임을 시간순으로 한눈에. 마음에 들면 바로 연락.

■ 픽업 게임
정규 팀이 아니어도 OK. 오늘·이번 주 열리는 픽업 게임에 바로 참가.

■ 도시락 & 식단표
마음에 든 팀은 '도시락'에 담아두고, 운동 시간은 '식단표'로 한 주를 한눈에.

■ 밥친구
초대코드로 밥친구를 맺고 서로의 식단표를 겹쳐 보세요. 같은 팀·같은 시간이면 '합석'!

■ 밥이름 & 포장하기
누룽지·주먹밥·비빔밥… 나만의 밥이름을 네임카드로 포장해 인스타 스토리에.

■ 안치기 — 라운드 자동 배치
6인제도 9인제도. 온 사람만 넣으면 라운드별 코트 배치가 나와요. 출전과 대기를 고르게 나누고, 사람이 모자라면 어떤 자리가 비는지 알려줘요. 로그인 없이 픽업 탭에서 바로.

■ 팀을 운영한다면
팀 관리자가 되어 팀 정보를 직접 고치고, 게스트 급구·식구 모집을 올려 사람을 모아보세요.

■ 믿을 수 있는 정보
팀·크루마다 '최종 확인일'을 표시하고, 틀린 정보는 앱 안에서 바로 신고.

■ 간편 공유
카카오톡·인스타 스토리 카드로 우리 팀을 친구에게 한 번에.

네이티브 앱이라 지도는 부드럽고 실행은 빠릅니다.
한국어·영어 지원. 지금 시작해보세요! 🏐
```
- **EN**
```
🏐 Want to play volleyball in Korea — but don't know where to start?

Nulloongzi-do puts volleyball clubs across Korea on a single map.
From the team down your street to a spot you can grab this week.

■ Find on the map
Every club as a pin. Tap your neighbourhood and see who plays there.

■ New area alerts
When you move or stay somewhere new, we'll tell you if there's a volleyball team nearby. It's optional and off by default. For these alerts, Nulloongzi-do uses location data even when the app is closed or not in use. Your location stays on your phone and is never sent to our servers.

■ Filters that fit
Narrow by region, weekday, and who plays (men / women / mixed) — or show only teams calling for guests or recruiting members.

■ 🍚 Room for one more?
Guest calls, drop-in friendly teams and pickup games you can join this week, in time order. Like one? Contact them right away.

■ Pickup games
No club membership needed. Join a game happening today or this week.

■ Lunchbox & schedule
Pack the teams you like into your Lunchbox and see your week of games on one schedule.

■ Rice friends
Connect with an invite code and overlay each other's schedules. Same team, same time — you're sharing a table!

■ Rice-name & gift wrap
Nurungji, Jumeokbap, Bibimbap… wrap your own rice-name into a name card for your Instagram story.

■ Anchigi — automatic round draws
6-a-side and 9-a-side. Add who turned up and it fills the court round by round, spreading play and bench time evenly — and when you're short, it shows which seats you still need. Right in the Pickup tab, no sign-in.

■ Running a team?
Become a team admin to edit your team's info and post guest calls or member recruiting.

■ Information you can trust
Every team shows when it was last verified, and you can report bad info in-app.

■ Share in one tap
Send your team to friends as a KakaoTalk or Instagram story card.

English and Korean throughout. Start today! 🏐
```
> **EN 전체 설명은 KO 를 직역한 것이 아니다.** 영어 사용자는 '한국에서 배구를 어떻게
> 시작하나'가 첫 질문이라 도입부를 그 각도로 잡았다. 나머지 항목은 KO 와 1:1 로 맞춘다 —
> 한쪽에만 있는 기능이 생기면 다음 사람이 어느 쪽이 최신인지 알 수 없다.

> ⚠️ 마지막 줄 "문의: (지원 이메일)" 은 Play Console의 **연락처 이메일** 필드에 넣으므로 본문에선 생략.

### 1.1 콘솔 대조표 (2026-09-07 브라우저 점검 결과)

콘솔 값이 위 정본과 어긋난 3건. **위 §1 블록을 그대로 덮어쓰면 셋 다 해소된다.**

| # | 필드 | 콘솔에서 확인된 문제 | 조치 |
|---|---|---|---|
| 1 | 전체 설명 | 한 문장만 들어가 있음 — 기능 설명이 통째로 빠짐 | §1 「전체 설명」 KO 블록 전체 붙여넣기 |
| 2 | 간단한 설명 | `배구플 땐` — 오타로 보이는 문구. **레포 어디에도 없는 콘솔 전용 텍스트**(양 레포 grep 확인)라 코드 수정으로는 안 고쳐진다 | §1 「간단한 설명」 KO 블록으로 교체 |
| 3 | 앱 이름 | "픽업"이 빠져 있음 — 픽업이 정규 팀과 함께 두 축인데 이름에서 안 보인다 | `누룽지도: 배구 동호회·픽업 지도` (18자) |

점검 3건 밖이지만 같은 필드를 손대며 함께 채운 것 (필요 없으면 빼도 된다):

| 필드 | 무엇이 빠져 있었나 |
|---|---|
| 전체 설명 KO | **안치기**가 한 줄도 없었다 — 2.4.0 에 들어온 뒤 스토어 설명을 갱신하지 않았고, 이번 릴리즈로 사용자에게 처음 나가는 기능이다. '믿을 수 있는 정보'(최종 확인일·신고)도 함께 추가. |
| 전체 설명 EN | 아예 없었다. 간단한 설명만 EN 이 있고 전체 설명은 KO 뿐이라 영어 등록정보가 반쪽이었다. i18n 이 비한국어 브라우저에 EN 을 기본으로 주는 제품인데 스토어에서 끊긴다. |

> 2번은 원문을 확보하지 못했다(콘솔 화면으로만 확인). 어느 필드에 있었는지까지만
> 기록하고, 문구 자체는 위 정본으로 통째 교체하는 방식으로 처리한다 — 부분 수정하려
> 들면 또 다른 사본이 생긴다.

#### 처리 결과 (2026-09-08 브라우저 재점검, 확인값)

3건 모두 콘솔에 **입력 완료**. 다만 **아직 게시 전이다.**

| # | 콘솔 현재 값 | 상태 |
|---|---|---|
| 1 | 전체 설명 11문단 / 564자 (안치기·믿을 수 있는 정보 포함) | 게시 준비됨 |
| 2 | `배구플` 문자열 없음 — 페이지 전체 텍스트에서 사라짐 | 게시 준비됨 |
| 3 | `누룽지도: 배구 동호회·픽업 지도` (18/30) | 게시 준비됨 |
| + | 영어(en-US) 로케일 신규 등록, 전체 설명 984자 | 게시 준비됨 |

> ⚠️ **관리형 게시가 켜져 있다.** 위 4건은 "변경사항이 게시 준비됨" 상태로
> 대기 중이고, 콘솔에서 **`변경사항 4개 게시`를 눌러야** 실제 스토어에 반영된다.
> 누르기 전까지 사용자가 보는 스토어 페이지는 옛 텍스트다 — 콘솔 입력란에
> 새 값이 보인다고 반영된 것이 아니다. 이 문서가 "확인한 값만" 을 고집하는
> 이유가 정확히 이 구분이다.

영어 앱 이름은 이 문서에 없던 값이라 여기 남긴다(콘솔에서 확인):
`Nulloongzi-do: Volleyball Map`

#### 2026-09-20 갱신 — 안치기 문단을 고쳤다 (콘솔 미반영)

안치기가 6인제 5-1·6-2 와 9인제 포메이션(속공 1·2·3)을 지원하고, 인원이 모자라도
뽑아서 비는 자리를 `(필요)` 로 알려주게 바뀌었다. §1 의 **전체 설명 KO·EN 안치기
문단**이 그 내용으로 갱신됐다.

| 필드 | 콘솔 상태 |
|---|---|
| 전체 설명 KO | **미반영** — 2026-09-08 에 넣은 옛 안치기 한 줄이 그대로 |
| 전체 설명 EN | **미반영** — 위와 같음 |

> 콘솔은 확인하지 않았다(이 문서 규칙대로 "확인한 값만" 적는다). 다음에 콘솔을
> 여는 사람이 §1 블록을 그대로 덮어쓰고, 관리형 게시라 **게시 버튼까지 눌러야**
> 한다. 그때 이 표를 확인값으로 바꿔 주기 바란다.

#### 2026-10-22 갱신 — 새 기능 문단을 더했다 (콘솔 미반영)

전체 설명 KO·EN 에 그동안 빠져 있던 기능을 더했다: **🍚 여기 자리 있어요?**(이번 주 갈 곳),
필터의 게스트 급구·식구 모집, **도시락 & 식단표**, **밥친구**(합석), **밥이름 & 포장하기**,
**팀을 운영한다면**(관리자·급구·식구 모집). 앱 아이콘은 새 로고(`assets/store/play-icon-512.png`),
피처 그래픽은 새 로고·새 지도 화면으로 다시 만들었다. 콘솔에 넣으면 이 표를 확인값으로 바꾼다.

**글자수 여유** (Play 상한 대비, 괄호는 콘솔이 센 값):
앱 이름 18/30 · 간단한 설명 KO 42(43)/80 · EN 73/80 ·
전체 설명 KO 865/4000 · EN 1629/4000(2026-10-22 문안, 이 문서 기준 글자 수).

> 콘솔 카운트가 1~2자 더 많다. 이모지·줄바꿈을 세는 방식이 달라서지 문안이 다른
> 게 아니다 — 다음에 보고 "안 맞는다"며 고치지 말 것.
> **EN 간단한 설명은 여유가 7자뿐이다** — 여기만 손댈 때 상한을 다시 세어볼 것.

### 출시 노트 (What's new · v2.13.0)

> **번호 이력 (확인한 값만).**
> 최신 → 과거 순. 모두 콘솔 출시 내역에서 확인한 값이다(2026-09-08).
>
> | versionCode | 상태 |
> |---|---|
> | **41 (2.20.1)** | 준비 중. 40 + 등록할 때 핀 위치의 주소가 비던 것 고침(로그인 전에도 주소를 읽음). **서버 `reverseGeocode`·`geocodeAddress`(웹 저장소)를 먼저 배포해야 주소가 잡힌다.** 권한과 데이터 보안 설문은 그대로. 출시 노트: 아래 41 노트. |
> | 40 (2.20.0) | 내부 테스트에만 올림, **프로덕션에는 내지 않고 41 로 대체**(#134). 39 + 휴가·휴강·명절을 날짜로 비우기 · 길을 찾는 동안 직선 점선을 그리지 않기(#132). 권한과 데이터 보안 설문은 그대로. 출시 노트: 아래 40 노트. |
> | 39 (2.19.0) | **프로덕션 게시됨** (2026-12-31 Sungwon 확인, 심사 제출 2026-12-29 10:59, Release AAB run 51609319394, 커밋 `e70a75f`). 38 + 새 동네 알림(#123)**만**. 백그라운드 위치 권한이 처음 들어가 위치 권한 신고서와 영상을 함께 낸다. 스토어 설명(KO·EN) 변경도 함께 제출. 출시 노트: 아래 39 노트. |
> | 38 (2.18.0) | **프로덕션 게시됨** (2026-12-29 Sungwon 확인, 심사 제출 2026-12-24 23:12, Release AAB run 51547629910, 커밋 `114391a`). 데이터 보안 설문 변경도 함께 제출. 37 + 안치기 이미지 모두 저장(#129) · 가벼운 화면과 기록 누적표(#130) · 내 일정에 맞춘 추천과 식단표 세 겹, 장소·일정을 자동 백업에서 빼기(#131). 새 동네 알림(#123)은 **넣지 않음**. 출시 노트: 아래 38 노트. |
> | 37 (2.17.0) | 내부 테스트 출시 (2026-12-24 15:13, Release AAB run 51515807626, 커밋 `41167db`). **프로덕션에는 내지 않음** — 다음 빌드에 안치기 새 화면(#129·#130)과 일정 추천을 묶는다. 36 + 내 장소에서 찾기(#124) · 안치기 이미지로 저장(#126) · 안치기 하루치 뽑기·도착 시각(#127). 새 동네 알림(#123)은 **넣지 않음**(따로 심사). 출시 노트: 아래 37 노트. |
> | 36 (2.16.0) | **프로덕션 게시됨** (2026-12-23 08:49, Release AAB run 51182078940). 데이터 보안 설문 변경도 함께 게시. 35 + 안치기: 출전 비율로 맞추기 · 소속을 빼고 자유 편성에도 팀 고정 · 뽑은 배치에서 사람 바꾸기 · 9인제 팀 인원 2~9명(#120). 출시 노트: 아래 36 노트. |
> | 35 (2.15.0) | 심사 승인됐지만 **게시하지 않음** — 36 으로 대체 (2026-12-22 22:50 제출, Release AAB run 51068463180). 내부 테스트에는 출시됨. 34 + 안치기 연속 휴식 줄이기(#118) · 남자겜·여자겜·소속 묶기(#119). 출시 노트: 아래 35 노트. |
> | 34 (2.15.0) | 빌드됨, **올리지 않음**(run 51055545278). 33 + 폼 시트가 자판 높이만큼 잘리던 문제 수정. |
> | 33 (2.15.0) | 빌드됨, **올리지 않음**(Release AAB run 51006782977). 32 + 위쪽 창 물방울 움직임(#115) · UX 개선 10가지(#116). |
> | 32 (2.15.0) | 빌드됨, **올리지 않음**(Release AAB run #41). 31 + 네임카드에서 고객센터 버튼 빼기(입구는 지도 맨 위). 출시 노트는 31 노트 그대로. |
> | 31 (2.15.0) | 내부 테스트 출시 (2026-12-22, Release AAB run #40). 30 + 고객센터·문의하기·답글 푸시·지도 위쪽 한 줄(#112) · 팀 등록 폼 먼저·저장 전 위치 확인·로그인 전 도시락(#111) · 화면 모양을 웹에 맞춤(#113). **게시 전에 데이터 보안 설문의 '기기 또는 기타 ID' 목적에 '앱 기능'을 더할 것**(§5). 출시 노트: 아래 31 노트. |
> | 30 (2.14.2) | 프로덕션 게시됨 (2026-12-04). Release AAB run #39(main `7cb7209`). 안치기: 신청 포지션 다 해보기 · 웹과 같은 자리 색. |
> | **29 (2.14.1)** | **빌드** (2026-11-23). Release AAB run #38 · 디버그 APK run #105(브랜치 `claude/tender-wright-cohwoy` 커밋 `7dfdf5b`). 28 + 안치기: 뽑아 둔 배치 저장(앱이 꺼져도 확정 전 배치 유지) · ☕ 라운드 첫 경기 쉬기 · 같이 뛴 사람 섞기(stat.mates). |
> | 28 (2.14.0) | **프로덕션 게시됨** (2026-11-16 사용자 확인 — 콘솔에서 검토 제출, Claude in Chrome). 출시 노트: 위 28 노트(KO/EN). Release AAB run #37(브랜치 `claude/tender-wright-cohwoy` 커밋 `6794b18`), 디버그 APK run #104(같은 커밋). 픽업 상세 시트 수정 포함: 접힌 상태에서도 본문 스크롤 · 장소 이름과 주소가 같으면 한 번만 · 주소 복사/길찾기 알약이 길면 아랫줄에 나란히 · 등록 때 주소칸이 비면 장소 이름으로 위치 찾기. 앞서 뽑은 run #36 · #103(`1b7bc5b`)은 올리지 않았고 버린다(같은 28 번호, 쓰지 말 것). 27 (지도 마커 수정 #100 — 브랜치를 합쳐 포함) + 안치기 날짜별 저장(날짜마다 명단·참석·기록 따로, ＋ 새 날짜·지금 명단 가져오기) · 명단 이름 바꾸기(✎) · 6인제 자리를 한국어에서도 S·OP·OH·MB·Lib 로. Release AAB run #35 는 Flutter stable 3.50.0 의 Gradle 9.3.1 최소 요구로 실패 → 워크플로를 3.47.9 로 고정해 run #36 으로 다시 뽑았다. 27 은 run #34 가 이미 썼으므로 쓰지 않는다. |
> | 27 (2.13.1) | 빌드됨, **올리지 않음** — 마커 수정은 28 에 포함돼 나갔다 (2026-11-04). Release AAB run #34(브랜치 `ccr-f10ab9d6-nvlaj2` 커밋 `0131809` — PR #100 머지 전 head). 26 + 필터 적용 → 초기화 적용 뒤 지도 마커가 전부 사라지던 것 고침 · 지도 마커를 장면 → 두 층(발견/신호)으로(그리기 한 번에 하나 · 확대해도 이름표 유지 · 검색창 300ms 모아 그리기, #100). 디버그 APK(run #101)로 사용자 실기기 확인 완료. 출시 노트: 아래 27 노트. |
> | 26 (2.13.0) | 프로덕션 게시됨 → 28 로 대체 (2026-10-30 사용자 확인). Release AAB run #33(main `d612872`). 25 + 안드로이드 13+ 테마 아이콘(단색 로고 monochrome, #92) · 빈 화면 단색 로고(#93) · 밥친구 아바타 밥그릇을 단색 로고로(#94) · GA 파라미터 글자로(#95) · 🎬 릴스 프레임(9:16 투명 PNG 갤러리 저장, #96 · 상세 릴스 칸 머리줄 버튼, #98). 출시 노트는 26 전용(릴스 프레임·단색 로고·자잘한 손질). 앞서 뽑은 26(run #30·#32)·27(run #31)은 올리지 않았고 버린다. 다음 빌드는 27 부터. |
> | 25 (2.13.0) | 프로덕션 게시됨 → 26 으로 대체 (2026-10-23, 2026-10-30 콘솔 최신 버전 화면에서 확인 — 설치 사용자 56%). Release AAB run #29(main `f5aa5d8`). 24 + 바텀시트 끊김 수정(#90: 시간표 모프 매 프레임 재배치 제거·릴스 커버 미리 읽기·마커 탭 시 카메라 120ms 늦게·로고 작은 크기로 디코딩). |
> | 24 (2.13.0) | 콘솔 프로덕션 초안에 올렸다(2026-10-22). 2026-10-30 콘솔 최신 버전 화면의 프로덕션은 25 다(24 가 따로 나갔는지는 확인 안 함). Release AAB run #28(main `433b684`). 새 로고·누룽지 테마·회원 탈퇴·바텀시트 모션(#83·#84·#86). |
> | 23 (2.12.1) | **Play 에 올라감** (2026-10-21 사용자 확인 — 마지막으로 쓴 번호). 24 로 대체 예정. 자리 띠 1분마다 다시 계산·날짜 칩 오늘+8일까지 · 관리자 신청 안내 창이 떠 있는 동안 버튼이 돌지 않음 · 급구/식구 모집 시트를 저장 중에 닫아도 안내·새로고침(#78), 관리자 신청 거절 사유 문장(#80 — 운영자가 카톡에서 고른 사유), 대략 위치 안내 문구에서 '학교·공공 체육관' 특정 빼기 + 캡처 촬영 흐름(캡처 빌드 전용, 일반 빌드엔 영향 없음)(#81). |
> | 22 (2.12.0) | **프로덕션 게시됨** (2026-10-06 사용자 확인). Release AAB run #24(main `290c685`) 산출물. 관리자 신청 안내 창·관리자 규칙 정리(#72), 게스트 급구 = 운동 한 번·자동 내려감(서버 `postUrgent`), 🍚 식구 모집 · 🥄 맛보기 환영 · 🍚 여기 자리 있어요?(#73), 일정표 칸 방어(#75), 대신 올린 픽업 크루는 자리 목록에서 제외(#76). **run #22·#23 산출물은 게시 전 점검에서 고친 것이 빠져 있어 올리지 않았다(같은 22 번호, 쓰지 말 것).** **이 버전부터 급구는 서버로만 올라간다 — 21 이하에서는 급구 올리기가 실패한다(내리기는 됨).** 지금 사용자가 받는 버전(23 이 게시되면 대체됨). |
> | 21 (2.11.0) | **프로덕션 게시됨** (2026-10-01 사용자 확인). Release AAB run #21(main `923c7e3`) 산출물. 웹과 같은 누룽지 모양·말투(#67): 지도 위 버튼 둥근 사각형, 급구 표시 대비, 스낵바·확인 창 모양, 입력 칸 바로 아래 안내, 도시락 직접 담기 한 창, 알림·안내 문구 `~해요`. 22 로 대체됨. |
> | 20 (2.10.1) | **프로덕션 게시됨** (2026-09-30 사용자 확인). Release AAB run #20(main `c6c0de9`) 산출물. 모집 대상 괄호 메모를 한 덩어리 칩으로(#64) + 계측 정리(화면 변화 없음 — 필터·화면 언어·공유 출처·소셜 가입 계측, debug 빌드 GA 수집 끔). 21 로 대체됨. |
> | 19 (2.10.0) | **프로덕션 게시됨** (2026-09-29 사용자 확인). Release AAB run #19(main `d29fe81`) 산출물. 포장하기 인스타 스토리 직행 공유 + 카드 여백 140 + 운영자 릴스 숨김(`reels_hidden`) 반영 + 릴스 10개 상한. 20 으로 대체됨. |
> | 18 (2.9.0) | **프로덕션 게시됨** (2026-09-28 사용자 확인). Release AAB run #18(브랜치 `claude/share-bapdogam`, 커밋 `c20f044` — main `4e01aa2` 와 같은 코드) 산출물. 포장하기 개편: 네임카드(밥도감 · 상차림) / 식단표 두 장, 둘 다 9:16. 19 로 대체됨. |
> | 17 (2.8.0) | 업로드됨 (2026-09-28 사용자 확인 — 올리고 폰에 받음). Release AAB run #17(브랜치 `claude/release-2.8.0`) 산출물. 밥친구·합석 + 공유 카드 리디자인 + 공식 닉네임 보호 + 앱 링크 루트(`/`) 한정. 18 로 대체됨. |
> | 16 (2.7.0) | **프로덕션 게시됨** (2026-09-28 사용자 확인). 릴스 커버 카드 + 릴스 계측 + 안치기 6·9인제 개편. 17 로 대체됨.
> | 15 (2.7.0) | **건너뜀.** run #13 이 15 를 빌드해 뒀는데(커밋 `d489c92`) Play 에 올린 적이 있는지 확인값이 없다. 업로드됐다면 같은 번호가 거부되므로 16 으로 넘겼다 — 번호는 연속일 필요가 없다. 그 산출물엔 안치기 개편도 없다. |
> | **14 (2.6.0)** | **프로덕션 게시됨** (2026-09-15 확인). Release AAB run #12(커밋 `ec0bb38`) 산출물. 팀 관리자 권한 + 위치 공개 수준. 16 으로 대체됨. |
> | 13 (2.5.2) | 업로드함. 14 로 대체됨. (게시 여부는 확인하지 못한 채 넘어갔다 — 14 가 나갔으므로 이제 의미 없다.) |
> | 12 (2.5.1) | 2026-09-07 22:20 게시, 설치 18회(2026-09-08 확인). Release AAB run #10 산출물. |
> | 11 (2.5.0) | 2026-09-07 11:27 출시 → 같은 날 22:20 에 12 로 대체됨. run #9(커밋 `9064f10`) 빌드분. |
> | 10 (2.4.0) | **AAB 를 만든 적이 없다** — 스토어에 나간 적 없음(Release AAB 실행 이력으로 확인). |
> | 9 (2.3.0) | 12 이전의 라이브. 대체됨. |
>
> 번호는 재사용할 수 없다. 40 까지 썼으므로 다음은 41 이다(pubspec 을 `2.x.y+41` 으로 올리고 빌드).
>
> **41(2.20.1) 노트 — 39 이후 변경분(40 은 게시하지 않아 함께 적음).** 콘솔(UTF-16) 기준 KO 254자 / EN 463자(상한 500):
> ```
> 📅 쉬는 날에도 맞는 팀
> 휴가나 휴강, 명절처럼 그날만 일정이 빌 때 날짜로 비우고 갈 수 있는 팀을 찾아요.
>
> • 내 장소 지도에서 날짜를 고르고 그날 일정을 누르면 그날만 빠져요. 다시 누르면 돌아와요.
> • 긴 휴가나 방학은 내 일정의 '일정 비는 날'에 적어요.
> • 내 일정이 있으면 도시락 식단표가 오늘부터 7일을 보여요.
> • 길을 찾는 동안 지도에 직선이 먼저 그려지지 않아요.
> • 팀이나 게임을 등록할 때 지도에서 고른 핀의 주소가 채워져요.
> ```
> ```
> 📅 Teams for your days off
> On holiday or no class that day? Clear the date and see which teams you can make.
>
> • On the My places map, pick a date and tap that day's plan to skip it. Tap again to put it back.
> • For longer breaks, add "Days off" in My schedule.
> • With a schedule set, the Lunchbox timetable shows the next 7 days.
> • No more straight line on the map while we look up your route.
> • Dropping a pin when you add a team or game now fills in its address.
> ```
>
> **40(2.20.0) 노트 — 39 이후 변경분.** 콘솔(UTF-16) 기준 KO 217자 / EN 392자(상한 500):
> ```
> 📅 쉬는 날에도 맞는 팀
> 휴가나 휴강, 명절처럼 그날만 일정이 빌 때 날짜로 비우고 갈 수 있는 팀을 찾아요.
>
> • 내 장소 지도에서 날짜를 고르고 그날 일정을 누르면 그날만 빠져요. 다시 누르면 돌아와요.
> • 긴 휴가나 방학은 내 일정의 '일정 비는 날'에 적어요.
> • 내 일정이 있으면 도시락 식단표가 오늘부터 7일을 보여요.
> • 길을 찾는 동안 지도에 직선이 먼저 그려지지 않아요.
> ```
> ```
> 📅 Teams for your days off
> On holiday or no class that day? Clear the date and see which teams you can make.
>
> • On the My places map, pick a date and tap that day's plan to skip it. Tap again to put it back.
> • For longer breaks, add "Days off" in My schedule.
> • With a schedule set, the Lunchbox timetable shows the next 7 days.
> • No more straight line on the map while we look up your route.
> ```
>
> **39(2.19.0) 노트 — 38 이후 변경분(새 동네 알림뿐).** 콘솔(UTF-16) 기준 KO 200자 / EN 371자(상한 500):
> ```
> 🔔 새 동네 알림
> 이사하거나 낯선 동네에 머물 때 근처에 배구팀이 있으면 먼저 알려 드려요. 지도 위쪽 📣를 누르고 맨 아래 '알림 받기'에서 켜요.
>
> • 켠 사람에게만, 하루에 한 번까지 와요.
> • 앱을 닫아 두어도 위치를 써서 알려 드려요. 위치는 휴대폰 안에서만 쓰고 서버로 보내지 않아요.
> • 알림을 누르면 그 팀이나 근처 팀 목록이 바로 열려요.
> ```
> ```
> 🔔 New area alerts
> When you move or stay somewhere new, we'll tell you if there's a volleyball team nearby. Tap 📣 at the top of the map, then "Get alerts".
>
> • Off by default, and at most one alert a day.
> • Uses your location even when the app is closed. It stays on your phone and is never sent to our servers.
> • Tap the alert to see the team, or a list of teams nearby.
> ```
>
> **38(2.18.0) 노트 — 프로덕션 36 이후 변경분 전부(37 은 내부 테스트만).** 콘솔(UTF-16) 기준 KO 331자 / EN 475자(상한 500):
> ```
> 🏠 내 장소에서 찾기
> 집이나 회사, 학교 사이에 들를 수 있는 팀과 픽업을 지도 위 경로로 보여요. 장소는 이 기기에만 저장해요.
>
> 📅 내 일정에 맞춘 추천
> 요일별 일정과 운동할 요일을 적으면 시간이 맞는 팀만 골라, 나갈 시각부터 돌아올 시각까지 보여요. 도시락 식단표에서도 함께 볼 수 있어요. 일정도 이 기기에만 저장해요.
>
> 🏐 안치기
> • 하루치를 한 번에 뽑아 출전 수를 고르게 맞춰요.
> • 늦게 오고 먼저 가는 시각을 시계 하나로 정해요.
> • 누적표와 배치를 그림으로 갤러리에 한 번에 저장해요.
> • 글을 줄여 화면이 가벼워졌고, 기록에서 경기마다 자리와 휴식을 볼 수 있어요.
> ```
> ```
> 🏠 Search from my places
> See teams and pickup games on the way between home, work or school.
>
> 📅 Fits your schedule
> Add your week and the days you want to play. See only teams that fit, with when to leave and get back. Places and schedule stay on this device.
>
> 🏐 Lineup maker
> • Draw the whole day at once with even playing time.
> • Set arrival and leave times with one clock.
> • Save every image to your gallery.
> • Cleaner screens, with seats and rests per game in the record.
> ```
>
> **37(2.17.0) 노트 — 프로덕션 36 이후 변경분만.** 콘솔(UTF-16) 기준 KO 281자 / EN 410자(상한 500):
> ```
> 🏠 내 장소에서 찾기
> 집이나 학교, 회사를 담아 두면 그 사이에 들를 수 있는 팀과 픽업을 지도 위 경로로 보여요. 핀을 누르면 들러 가는 길과 더 걸리는 시간이 나와요. 대중교통·자가용·도보·자전거·PM 중에 골라요. 장소는 이 기기에만 저장해요.
>
> 🏐 안치기
> • 하루치 한꺼번에 뽑기: 남은 라운드를 통째로 뽑아 출전 수를 맞추고, 이어서 쉬는 일을 줄여요.
> • 늦게 옴: 오는 시각을 정하면 그 뒤 경기부터 넣어요.
> • 이미지로 저장: 누적표와 라운드 배치를 그림으로 저장하고 보낼 수 있어요.
> ```
> ```
> 🏠 Search from my places
> Save home, school or work and see teams and pickup games along the way. Tap a pin for the route and the extra time, by transit, car, foot, bike or scooter. Places are saved only on this device.
>
> 🏐 Lineup maker
> • Draw the whole day at once, with even playing time and fewer back-to-back rests.
> • Set a late arrival time for anyone.
> • Save the summary and each round as images to share.
> ```
>
> **36(2.16.0) 노트 — 프로덕션 30 이후 변경분 전부(35 가 게시되기 전에 대체해도 맞게).** 콘솔(UTF-16) 기준 KO 402자 / EN 469자(상한 500). EN 마지막 줄은 콘솔에서 500자를 넘어 줄였다:
> ```
> 💬 고객센터
> 지도 왼쪽 위에서 문의하고 답글을 봐요. 원하면 답이 왔을 때 알림도 받아요.
>
> 🗺 지도 위쪽을 한 줄로
> 누르면 창이 물방울처럼 펴져요. 검색과 조건 고르기는 한 창으로 합쳐서, 고르는 즉시 몇 곳인지 보여요.
>
> 📝 팀 등록이 쉬워졌어요
> 로그인 없이 먼저 쓰고, 등록할 때 로그인해요. 저장 전에 지도에서 위치를 확인해요.
>
> 🍱 로그인 전에도 도시락
> 팀을 바로 담고, 잘못 빼면 되돌릴 수 있어요.
>
> 🏐 안치기
> 늦게 온 사람도 있던 시간만큼 고르게 뛰고, 이어서 쉬는 일이 줄었어요. 뽑은 배치에서 사람을 바꾸고, 9인제 자유 편성은 팀 인원을 2~9명으로 정할 수 있어요.
>
> 🎨 화면을 웹과 같은 모양으로 다듬고, 상세 창이 손가락을 따라 부드럽게 움직여요. 짧은 진동은 휴대폰 설정을 따라요.
> ```
> ```
> 💬 Help center
> Ask us anything, with optional reply alerts.
>
> 🗺 One tidy top bar
> Panels open like a water drop, with live search and filters.
>
> 📝 Easier team registration
> Fill in the form first, log in when you submit.
>
> 🍱 Lunchbox without login
> Save teams right away and undo removals.
>
> 🏐 Lineup maker
> Fairer playing time, fewer back-to-back rests, swap players by hand, 2–9 per team in 9-a-side.
>
> 🎨 New look matching the website, smoother sheets, and light haptics.
> ```
>
> **35(2.15.0) 노트 — 프로덕션 30 이후 변경분 전부.** KO 367자 / EN 485자(상한 500):
> ```
> 💬 고객센터
> 지도 왼쪽 위에서 문의하고 답글을 봐요. 원하면 답이 왔을 때 알림도 받아요.
>
> 🗺 지도 위쪽을 한 줄로
> 누르면 창이 물방울처럼 펴져요. 검색과 조건 고르기는 한 창으로 합쳐서, 고르는 즉시 몇 곳인지 보여요.
>
> 📝 팀 등록이 쉬워졌어요
> 로그인 없이 먼저 쓰고, 등록할 때 로그인해요. 저장 전에 지도에서 위치를 확인해요.
>
> 🍱 로그인 전에도 도시락
> 팀을 바로 담고, 잘못 빼면 되돌릴 수 있어요.
>
> 🏐 안치기
> 두 경기를 이어서 쉬는 일이 줄었어요. 추가 기능을 켜면 남자겜·여자겜과 소속 묶기도 쓸 수 있어요.
>
> 🎨 화면을 웹과 같은 모양으로 다듬고, 상세 창이 손가락을 따라 부드럽게 움직여요. 짧은 진동은 휴대폰 설정을 따라요.
> ```
> ```
> 💬 Help center
> Ask us anything, with optional reply alerts.
>
> 🗺 One tidy top bar
> Panels open like a water drop, with live search and filters.
>
> 📝 Easier team registration
> Fill in the form first, log in when you submit.
>
> 🍱 Lunchbox without login
> Save teams right away and undo removals.
>
> 🏐 Lineup maker
> Fewer back-to-back rests, plus optional men's/women's games and club grouping.
>
> 🎨 New look matching the website, smoother sheets, and light haptics that follow your phone settings.
> ```
>
> **31·32(2.15.0) 노트 — 30 이후 변경분.** KO 272자 / EN 469자(상한 500):
> ```
> 💬 고객센터
> 지도 왼쪽 위에서 문의하고 답글을 볼 수 있어요. 원하면 답이 왔을 때 알림도 받아요.
>
> 🗺 지도 위쪽을 한 줄로
> 고객센터·사용설명서·동호회|픽업·자리·검색을 한 줄에 모았어요. 사용법 영상도 바로 볼 수 있어요.
>
> 📝 팀 등록이 쉬워졌어요
> 로그인 없이 먼저 쓰고, 등록할 때 로그인해요. 저장 전에 지도에서 위치를 확인해요.
>
> 🍱 로그인 전에도 도시락
> 로그인하지 않아도 팀을 담을 수 있고, 나중에 로그인하면 합쳐져요.
>
> 🎨 화면을 웹과 같은 모양으로 다듬었어요.
> ```
> ```
> 💬 Help center
> Ask us anything from the top left of the map and read our replies. Turn on alerts to know when we answer.
>
> 🗺 One tidy top bar
> Help, guide, Clubs | Pickup, open spots and search now sit in one row.
>
> 📝 Easier team registration
> Fill in the form first and log in when you submit. Check the spot on the map before saving.
>
> 🍱 Lunchbox without login
> Save teams right away. They merge into your account when you log in.
>
> 🎨 The app now looks like the website.
> ```
>
> **29(2.14.1) 노트 — 28 이후 변경분만.** KO 158자 / EN 334자(상한 500):
> ```
> 🏐 안치기 손질
> • 뽑은 배치를 바로 저장해요. 캡처해서 보내는 사이 앱이 꺼져도 확정 전 배치가 그대로 남아요.
> • ☕ 첫 경기 쉼: 라운드마다 첫 경기는 되도록 대기로 둬요. 자리가 빌 때만 들어가요.
> • 같이 뛴 사람을 기억해서, 늘 같은 사람끼리만 한 팀이 되지 않게 섞어요.
> ```
> ```
> 🏐 Anchigi updates
> • Draws are saved right away — if the app closes while you share a screenshot, the unconfirmed lineup is still there.
> • ☕ Sit 1st game: sits out the first game of each round when possible, playing only if a seat would be empty.
> • Remembers who played together and mixes teams so the same people aren't always paired.
> ```
>
> **28(2.14.0) 노트 — 프로덕션 26 이후 변경분(27 마커 수정 포함).** KO 302자 / EN 466자(상한 500):
> ```
> 🏐 안치기, 날짜별로 저장
> 픽업 날짜마다 명단·참석·기록을 따로 받아 둘 수 있어요. 지금 명단을 그대로 가져와 새 날짜를 만들 수도 있어요. 명단 이름은 ✎로 바로 바꾸고, 6인제 자리는 S·OP·OH·MB·Lib로 표시해요.
>
> 📍 픽업 상세가 더 편하게
> 시트를 끌어 올리지 않아도 안에서 스크롤돼요. 장소 이름과 주소가 같으면 한 번만 보여 주고, 주소가 길면 주소 복사·길찾기 버튼이 아래에 나란히 놓여요. 등록할 때 주소칸을 비워도 장소 이름으로 위치를 찾아요.
>
> 🗺 지도 손질
> 필터를 초기화하면 지도 핀이 사라지던 문제를 고쳤어요.
> ```
> ```
> 🏐 Anchigi by date
> Keep a separate roster, attendance and record for each pickup date, or copy your current roster to a new date. Rename players with ✎. 6-a-side seats show as S, OP, OH, MB, Lib.
>
> 📍 Easier pickup details
> Scroll inside the sheet without pulling it up. Matching venue and address show once; long addresses put Copy and Directions side by side below. Hosts can find the spot by venue name alone.
>
> 🗺 Map fix
> Pins no longer vanish after resetting filters.
> ```
>
> **27(2.13.1) 노트 — 26 이후 변경분만:**
> ```
> 🗺 지도 손질
> 필터를 초기화하면 지도 핀이 사라지던 문제를 고쳤어요.
> 크게 확대해도 팀 이름표가 빠지지 않고, 검색할 때 지도가 덜 깜빡여요.
> ```
> ```
> 🗺 Map fixes
> Pins no longer disappear after you reset filters.
> Team name tags stay on when you zoom in, and the map flickers less while you search.
> ```
>
> 아래가 24(2.13.0) 의 노트 — **2.12.1(23) 이후 변경분만**. 23·22 의 노트는 접어 뒀다.

```
🍚 새 얼굴
누룽지도 로고가 새로워졌어요. 앱 아이콘과 첫 화면, 로그인 화면이 바뀌었어요.

🎨 더 누룽지다운 화면
필터 칩·스위치·탭·날짜 고르는 창까지 누룽지 색으로 맞췄어요. 날짜·시간 고르는 창도 한국어로 나와요.

✨ 손에 붙는 시트
팀을 누르면 시트가 지도와 함께 쓱 올라오고, 끌어 올리면 시간표가 자연스럽게 펼쳐져요. 필터는 검색창에서 내려와요.

🙋 계정 삭제
내 카드 맨 아래 '계정 삭제'로 바로 탈퇴할 수 있어요.

🛠 자잘한 손질
식단표 공유에서 같은 날 일정이 겹쳐도 팀 이름을 세로로 보여 줘요. 픽업 상세에서 뒤로가기를 누르면 목록으로 돌아가요.
```

**EN (en-US)**

```
🍚 A new look
New Nulloongzido logo on the app icon, launch and login screens.

🎨 Warmer screens
Chips, switches, tabs and date pickers in Nulloongzido colors. Pickers follow your app language.

✨ Smoother sheets
Team sheets slide up with the map; pull up to unfold the timetable. Filters drop from the search bar.

🙋 Delete account
Right from the bottom of your card.

🛠 Small fixes
Clearer shared timetables; Back from a pickup detail returns to the list.
```

<details><summary>2.12.1(23) 출시 노트 — 23 이 올라갈 때 쓴 문안</summary>


```
🍚 여기 자리 있어요?가 늘 최신으로
화면을 켜 둔 채로도 마감이 지난 급구와 끝난 운동은 알아서 빠져요.

🙋 관리자 신청 결과를 더 자세히
신청이 받아들여지지 않았을 때 이유를 알려 줘요.

🛠 자잘한 손질
급구·식구 모집을 저장하는 중에 창을 닫아도 저장 결과를 알려 줘요. 몇몇 안내 문구도 다듬었어요.
```

**EN (en-US)**

```
🍚 Room for one more? stays fresh
Expired guest calls and finished sessions drop off on their own, even if you leave the screen open.

🙋 Clearer admin request results
If your request isn't accepted, you'll see why.

🛠 Small fixes
Closing the guest call or member post sheet mid-save still confirms the result. Some wording was polished too.
```

</details>

<details><summary>2.12.0(22) 출시 노트 — 22 가 게시될 때 쓴 문안</summary>

```
🍚 여기 자리 있어요?
이번 주에 가서 뛸 수 있는 픽업, 게스트 급구, 맛보기 환영 팀을 시간순으로 한눈에 보고 바로 연락할 수 있어요.

🔥 게스트 급구
급구는 운동 한 번을 골라 올려요. 그 운동이 끝나면 저절로 내려가요.

🍚 식구 모집 · 🥄 맛보기 환영
새 회원을 받는 팀, 한 번 와서 같이 뛰어 봐도 되는 팀을 지도와 필터에서 찾을 수 있어요.

🙋 관리자 신청이 쉬워졌어요
어떤 사진을 올리면 되는지 먼저 알려 주고, 인증 전인 팀에도 신청할 수 있어요.
```

**EN (en-US)**

```
🍚 Room for one more?
This week's pickups, guest calls and drop-in teams in one list. Contact them in a tap.

🔥 Guest calls
Post a guest call for one session. It comes down on its own when that session ends.

🍚 Taking members · 🥄 Drop-ins welcome
Find teams taking new members or open to drop-ins, on the map and in filters.

🙋 Easier admin requests
See which photo to upload first, and request admin access for unverified teams too.
```

</details>

<details><summary>2.11.0(21) 출시 노트 — 21 이 게시될 때 쓴 문안</summary>

```
🍚 누룽지다운 모양으로
지도 위 버튼, 알림, 확인 창이 웹과 같은 누룽지 모양이 됐어요. 급구 표시도 더 또렷하게 보여요.

✏️ 빠뜨린 칸을 바로 알려줘요
팀이나 픽업을 등록할 때 빠뜨린 칸 바로 아래에 무엇을 적으면 되는지 알려줘요. 도시락 '직접 담기'는 이름과 시간을 한 번에 적어요.

🗣 말투를 다듬었어요
안내와 오류 문구를 짧고 알아보기 쉽게 바꿨어요.
```

**EN (en-US)**

```
🍚 A more Nurungji look
Map buttons, messages and pop-ups now match the website. Urgent tags are easier to read.

✏️ Clearer form hints
When you register a team or pickup, a hint appears right under any field you missed. "Pack your own" in the lunchbox now asks for the name and time in one step.

🗣 Friendlier wording
Notices and error messages are shorter and easier to follow.
```

</details>

<details><summary>2.10.1(20) 출시 노트 — 20 이 게시될 때 쓴 문안</summary>


```
🏷️ 모집 대상이 깔끔하게
'(구력 1년 이상)'처럼 괄호로 적은 메모가 조각나지 않고 한 덩어리로 보여요.

🔧 작은 개선
공유 링크와 앱 안정성을 다듬었어요.
```

**EN (en-US)**

```
🏷️ Cleaner "who's it for" tags
Notes written in brackets, like "(1+ year of play)", now stay together as one tag instead of being split up.

🔧 Small improvements
Share links and overall stability got a little polish.
```

</details>

<details><summary>2.10.0(19) 출시 노트 — 19 가 게시될 때 쓴 문안</summary>


```
📸 포장하기를 인스타 스토리로 바로
네임카드·식단표를 인스타 스토리에 바로 올릴 수 있어요. 링크는 자동으로 복사돼서 링크 스티커에 붙여넣기만 하면 돼요. 카드 위아래 빈 여백도 줄였어요.

🙈 부적절한 릴스는 가려져요
팀과 상관없거나 부적절한 인스타 릴스를 운영자가 숨길 수 있게 됐어요. 숨긴 릴스는 앱에서도 보이지 않아요. 팀 릴스는 최대 10개까지 올릴 수 있어요.
```

**EN (en-US)**

```
📸 Share your cards straight to your Story
Post your name card or schedule to your Instagram Story in one tap. The link is copied for you — just paste it into a link sticker. Cards also have less empty space at the top and bottom.

🙈 Off-topic Reels get hidden
Our team can now hide Instagram Reels that are unrelated or inappropriate. Hidden Reels no longer show in the app. Teams can add up to 10 Reels.
```

</details>

<details><summary>2.9.0(18) 출시 노트 — 18 이 게시될 때 쓴 문안</summary>

```
🍚 밥도감이 생겼어요
나는 무슨 밥일까? 밥 종류 25가지마다 도감 번호·희귀도·한 줄 성격이 생겼어요. 밥친구를 맺을수록 내 밥상이 채워지고, 혼밥에서 수라상까지 상차림이 올라가요.

🖼️ 포장하기가 두 장으로
네임카드(밥도감)와 식단표('화·목·토 저녁형'처럼 이번 주 운동 리듬) 중 골라 스토리로 바로 공유하세요.
```

**EN (en-US)**

```
🍚 Meet the Rice-dex
What rice are you? All 25 rice types now have a dex number, a rarity and a one-line personality. Every Meal Buddy fills your table — from a solo meal all the way up to a royal table.

🖼️ Two cards to share
Pick your name card (with your Rice-dex) or your weekly schedule ("Tue·Thu·Sat evenings") and post it straight to your story.
```

</details>

<details><summary>2.8.0(17) 출시 노트 — 17 이 나갈 때 쓴 문안</summary>


```
🍚 밥친구가 생겼어요
초대코드로 친구를 맺고 서로의 식단표(운동 일정)를 겹쳐 볼 수 있어요. 같은 팀에서 만나는 친구는 '합석'으로 표시되고, 함께 다니는 팀 수에 따라 한 숟갈 · 한 그릇 · 한솥밥으로 밥그릇이 차올라요. 보여줄 팀은 내가 고릅니다.

🖼️ 공유 카드가 새로워졌어요
피드(3:4)·스토리(9:16) 규격에 딱 맞게 다시 그렸고, 원하면 합석 친구도 카드에 넣을 수 있어요.

🔗 웹에서 로그인할 때 앱이 끼어들던 문제를 고쳤어요
```

**EN (en-US)**

```
🍚 Meal Buddies are here
Add friends with an invite code and overlay each other's weekly schedules. Friends on the same team show up as "sharing a table", and the bowl fills up with how many teams you share — a spoonful, a bowl, or the whole pot. You choose which teams to show.

🖼️ Fresh share cards
Redrawn to fit feed (3:4) and story (9:16) exactly — and you can add your table-mates to the card.

🔗 Fixed the app hijacking web sign-in
```

</details>

<details><summary>2.7.0(16) 출시 노트 — 16 이 게시될 때 쓴 문안</summary>


```
📷 팀 릴스가 더 깔끔해졌어요
팀 상세의 인스타 릴스가 실제 릴스 커버 이미지로 바로 보여요. 한 번 탭하면 인스타그램으로 넘어갑니다. 예전처럼 중간에 인스타 화면이 끼어드는 단계가 없어졌고, 상세 화면 스크롤도 가벼워졌어요.

🏐 안치기가 9인제도 짜줘요
6인제는 5-1·6-2, 9인제는 속공 수에 따라 2-4-3·3-4-2·4-3-2 로 자리를 잡아요. 사람이 모자라도 그냥 뽑고 비는 자리를 '(필요)'로 알려주니 누굴 더 불러야 하는지 바로 보입니다. 결과는 경기 하나씩 큼직하게, 확정 버튼은 화면 아래 고정.
```

> 안치기 문단은 **그 개편이 16 에 실릴 때만** 쓴다. 다음 빌드로 밀리면 이 문단을
> 그 버전 노트로 옮길 것 — 노트에 없는 기능이 나가는 것보다, 안 나간 기능이
> 노트에 있는 쪽이 더 나쁘다.

**EN (en-US)** — 영어 로케일을 2026-09-08 에 등록했는데 출시 노트는 한국어뿐이었다.
노트는 로케일별로 따로 들어가고, 비워 두면 영어 사용자에겐 아무 설명도 안 뜬다.
전체 설명과 같은 원칙 — 직역이 아니라 같은 내용을 영어로 쓴다.

> **출시 노트 상한은 로케일당 500자다**(전체 설명 4000자와 다르다). 지금 KO 291자 /
> EN 437자. 영어는 같은 내용을 쓰면 한글보다 길어져 처음 쓴 초안이 525자로 넘쳤다 —
> 여기 손댈 때마다 세어볼 것.

```
📷 Team Reels look cleaner
A team's Instagram Reels now show their real cover images. One tap opens Instagram — no extra screen in between.

🏐 Anchigi draws 9-a-side too
6-a-side runs 5-1 or 6-2; 9-a-side lines up as 2-4-3, 3-4-2 or 4-3-2 by how many quick hitters you have. Short on people? It still draws and marks the seats it couldn't fill as "needed", so you know who to call. One game at a time, confirm button pinned to the bottom.
```

</details>

<details><summary>2.6.0(14) 출시 노트 — 14 가 게시될 때 쓴 문안</summary>

```
🔒 대략적인 위치만 공개할 수 있어요
학교나 공공 체육관을 빌려 쓰는 팀을 위해, 지도에 정확한 핀 대신 동네 범위로 표시하는 선택지를 넣었습니다. 주소도 시·군·구까지만 보여요. 팀 등록·수정 화면에서 켜면 됩니다.

🙋 팀 관리자를 최대 3명까지
한 팀을 여러 명이 함께 관리할 수 있어요.
• 팀 인증을 신청하신 분은 자동으로 관리자가 됩니다
• 이미 인증된 팀은 팀 상세에서 '관리자 신청' — 증빙 사진을 올리면 확인 후 권한을 드려요
• 더는 팀을 맡지 않게 되면 스스로 빠질 수 있습니다
```

</details>

<details><summary>2.5.2(13) 출시 노트 — 13 을 건너뛴 사용자용</summary>

```
쓰다가 불편했던 것들을 고쳤어요.

• 팀 정보를 수정할 때 '모집 대상'의 기타 메모와 운동 시간이 비어 있던 문제를
  고쳤어요. 그대로 저장하면 적어두신 메모가 지워질 수 있었습니다
• 도시락통에서 팀을 고르면 지도도 그 팀 위치로 함께 이동합니다
• '월, 수, 금 19:00~22:00' 처럼 요일을 나열해 적은 일정이 마지막 요일에만
  표시되던 문제 수정
• 주소 대신 '석관중', '잠실학생체육관' 같은 체육관 이름으로도 위치를 찾을 수
  있어요. 찾으면 주소칸도 실제 도로명으로 채워집니다
```

</details>

<details><summary>2.5.1(12) 출시 노트 — 2.3.0 에서 건너뛴 사용자용</summary>

```
🏐 안치기: 라운드 배치 도구가 앱에 들어왔어요
누가 어느 코트에 들어갈지 자동으로 짜드립니다. 로그인 없이 픽업 탭에서 바로.

• 픽업 목록이 지도와 함께 보이는 시트로 바뀌었어요. 크루를 고르면 같은 화면이
  그대로 상세로 넘어갑니다
• 픽업 크루 상세에서 바로 길찾기 🚀
• 팀·크루의 '최종 확인일'을 표시 — 오래된 정보는 확인 필요로 알려드려요
• 잘못된 정보는 앱 안에서 바로 신고 (영업일 7일 이내 확인)
• 팀 등록할 때 지도에서 위치를 찍으면 주소가 자동으로 채워집니다
• 포장하기(공유 카드)를 새로 그렸어요 — 도시락통 그대로, 피드형·스토리형 각
  규격에 맞게. 웹에서 만든 카드와 결과가 같습니다
• 필터 결과가 좁을 때 지도가 빈 화면이 되던 문제 수정
```

</details>


**13(2.5.2)에 새로 들어가는 것 — 2.5.1(12) 이후**

| PR | 내용 | 사용자에게 보이나 |
|---|---|---|
| [#39](https://github.com/nulloongzi/null_oongzi-do-app/pull/39) | 장소 이름으로 찾았으면 주소칸을 실제 도로명으로 | ✅ |
| [#40](https://github.com/nulloongzi/null_oongzi-do-app/pull/40) | 수정 폼 프리필 복원 · 도시락통에서 지도 이동 · 요일 나열 파싱 | ✅ |
| #37 · #38 | 스토어 등록정보 문서 정리 | ❌ 문서만 |

<details><summary>12(2.5.1) 에 나갔던 미출시분 (2.3.0 이후) — 이력</summary>

| PR | 내용 | 사용자에게 보이나 |
|---|---|---|
| #20 | 공유 카드 재디자인 · 시간표 겹침 수정 | ✅ |
| #24 | 픽업 목록을 지도와 공존하는 드래그 시트로 재설계 | ✅ |
| #25 | 픽업 시트 드래그 버벅임 제거 | ✅ (체감) |
| #26 | 픽업 시트 최소(한 줄) 상태 제거 | ✅ |
| #27 | **안치기 네이티브 이식 (2.4.0+10)** | ✅ 새 기능 |
| #28 | 등록 폼 웹 패리티 — 주소 자동 채움·지오코딩 폴백·NSM 계측 | ✅ |
| #29 | 픽업 상세를 목록 시트의 모드로 | ✅ |
| #30 | 마케팅 캡처 파이프라인 | ❌ 내부 도구 |
| #31 | 신고·데이터 신뢰도·픽업 길찾기 (2.5.0+11) | ✅ |
| #34 | 필터 결과가 좁을 때 지도가 빈 화면이 되던 문제 · 릴스 제작 파이프라인 | ✅ (지도 수정분만) |
| #35 | **포장하기를 웹과 같은 레이아웃으로** (2.5.1+12) | ✅ |

</details>

<details><summary>이전 출시 노트 (v2.0.0)</summary>
```
누룽지도가 네이티브 앱으로 새로워졌어요! 🏐
• 훨씬 부드러운 지도, 빠른 실행
• 우리 동네 배구 동호회를 지도 한 눈에
• 지역·요일·대상으로 딱 맞는 팀 찾기
• 픽업 게임으로 오늘 바로 한 게임
• 마음에 든 팀은 '도시락'에 찜
• 나만의 '밥이름' 닉네임
지금 업데이트하고 더 가볍게 즐겨보세요!
```
</details>

### ASO 키워드(설명에 자연 노출 권장)
`배구` · `배구 동호회` · `배구 팀` · `픽업 게임` · `생활체육 배구` · `배구 모임` · `동호회 찾기` · `배구 지도` · `9인제 배구` · `6인제 배구` · `배구 포지션`

---

## 2. 스크린샷 세트 (폰, 1080×2400 원본)

Play는 **최소 2장, 최대 8장**. 아래 **8장 순서**(첫 3장이 목록 미리보기에 노출되니 임팩트 순).
업로드 파일은 Capture Marketing Assets 아티팩트의 **`store/`**(카피 오버레이 합성본, 1080×1920).
2026-10-22 세트는 레포에 넣어 두었다 → **`assets/store/screenshots/ko/`**, **`assets/store/screenshots/en/`**
(KO = run #70 main `433b684` 의 `store/`, EN = run #71 `capture_lang=en` 의 `screens/` 원본에 영어 카피로 같은 규격 합성).

| 순서 | 업로드 파일 | 화면 | 카피(합성본에 들어 있음) |
|---|---|---|---|
| 1 | `play_01_map_{ko,en}.png` | 지도 | 전국 배구 동호회, 지도 한 눈에 |
| 2 | `play_02_filter_{ko,en}.png` | 필터(탑시트) | 지역·요일·대상으로 딱 맞는 팀 |
| 3 | `play_04_detail_{ko,en}.png` | 클럽 상세 | 일정·회비·위치 확인하고 바로 연락 |
| 4 | `play_03_pickup_{ko,en}.png` | 픽업 | 오늘 당장 뛸 픽업 게임 |
| 5 | `play_05_lunchbox_{ko,en}.png` | 도시락 | 마음에 든 팀은 '도시락'에 찜 |
| 6 | `play_06_profile_{ko,en}.png` | 밥이름 | 나만의 '밥이름' 닉네임 |
| 7 | `play_08_story_{ko,en}.png` | 포장하기 | 내 카드 한 장으로 스토리에 자랑 |
| 8 | `play_07_share_{ko,en}.png` | 공유 | 카톡·인스타로 우리 팀 자랑 |

영어 카피(en): 1 Volleyball clubs across Korea, / on one map · 2 By region, day and who plays — / teams that fit ·
3 Schedule, fees and location — / contact in one tap · 4 Play today with / pickup games · 5 Like a team? / Pack it in your Lunchbox ·
6 Pick your own / rice-name · 7 One card for your / Instagram story · 8 Show off your team on / KakaoTalk & Instagram

> `play_09_login` 은 등록 제외(8장 상한). 한국어 등록정보엔 `_ko`, 영어(en-US)엔 `_en` 을 올린다.

**스샷 오버레이 규격(각 이미지 상단 ~18%)**
- 배경 크림 `#FFF8E1`, 카피 다크 `#4E342E` (Pretendard SemiBold ~64px), 핵심어만 옐로 `#FAC710`.
- 폰 목업 안에 실제 스샷(둥근 모서리). 하단 여백 크림.

---

## 3. 그래픽 자산 규격

| 자산 | 규격 | 상태 |
|---|---|---|
| 앱 아이콘 | 512×512 PNG(32bit, 투명 X) | ✅ 새 로고(2026-10-22) `assets/store/play-icon-512.png` — 크림 바탕, 가운데 76% 안에 로고(Play 가 둥글게 자른다) |
| **피처 그래픽** | **1024×500 PNG** | ✅ `assets/store/feature-graphic-1024x500.png` (2026-10-22 새 로고·새 지도 화면으로 다시 렌더 — 소스 `feature-graphic.html`, 나눔고딕) |
| 폰 스샷 | 1080×2400(9:20), 2~8장 | ✅ CI 자동 생산(7장) |
| (선택) 태블릿 | 7"/10" | 미제작 |

**피처 그래픽 카피**: `누룽지도` + `전국 배구 동호회를 지도 한 눈에 🏐` (크림 배경, 옐로 포인트, 우측 지도 미리보기).

---

## 4. AAB 를 어디서 받나

**로컬 빌드 산출물이 아니다.** 서명 키는 레포에 없고 GitHub Secrets 에만 있어서,
`build/app/outputs/bundle/release/app-release.aab` 는 CI 러너 안에만 존재한다.
로컬에서 `flutter build appbundle` 을 돌리면 `android/key.properties` 가 없어
**서명 없는 AAB** 가 나오고 Play 가 거부한다.

받는 경로:

1. GitHub → Actions → **Release AAB** → 원하는 실행 열기
2. 아래 **Artifacts** 의 `nulloongzido-release-aab` 다운로드 (zip)
3. 압축을 풀면 `app-release.aab`

> 아티팩트 보관 기한은 **14일**이다. 지났으면 워크플로를 다시 돌리면 된다.
> 브랜치 제한은 없다 — `Run workflow` 에서 ref 를 고를 수 있어 머지 전 브랜치에서도
> 뽑힌다(실제로 16 은 그렇게 뽑았다). 다만 스토어에 낼 물건은 머지 후 main 에서
> 뽑는 쪽이 낫다: 이 문서의 번호 이력이 "run #N(커밋)" 으로 추적되기 때문이다.
> 같은 커밋이면 같은 versionCode 가 나오므로, 이미 올린 버전이면 `build_number`
> 입력으로 올려서 빌드한다.

업로드는 Play Console → 프로덕션 → 새 버전 만들기 → 드래그 업로드.
출시명이 `16 (2.7.0)` 로 잡히는지 확인한다 — 위 번호 이력대로 14 까지는 이미 썼고 15 는 건너뛰었다.

## 5. 업로드 체크리스트
- [x] AAB 업로드 — 12 (2.5.1) 프로덕션 게시 완료 (2026-09-07 22:20)
- [x] 앱 이름 / 간단·전체 설명 붙여넣기 (2026-09-08 확인) — **단 게시 전**
- [ ] **콘솔에서 `변경사항 4개 게시` 누르기** ← 이걸 눌러야 스토어에 반영된다
- [ ] 스크린샷 8장 업로드(`assets/store/screenshots/{ko,en}/`, §2 순서) — KO·EN 각각
- [x] 피처 그래픽 1024×500 확정 → `assets/store/feature-graphic-1024x500.png` 그대로 업로드
- [ ] 앱 아이콘 512×512 확인
- [ ] 카테고리: `스포츠` / 태그: 배구·생활체육
- [ ] 연락처 이메일: `paulyoo999@gmail.com` (지원 메일 별도면 교체)
- [x] 개인정보처리방침 URL — 이미 새 주소로 저장돼 있음 (2026-09-07 확인)
- [ ] What's new 붙여넣기
- [ ] **답글 푸시가 들어간 첫 릴리스**: 데이터 보안 설문의 '기기 또는 기타 ID' 목적에 **앱 기능**을 더한다(푸시용 기기 토큰, 선택, 답을 보내면 삭제). 신고·문의의 답장받을 메일과 내용은 '이메일 주소'·'기타 사용자 제작 콘텐츠'의 앱 기능에 이미 들어 있다
- [x] **내 장소가 들어간 첫 프로덕션 릴리스(38)** (2026-12-24 반영: '주소'·'앱 내 검색 기록'을 수집함 · 공유 안 함 · 임시 처리 · 선택 · 앱 기능으로. '위치'는 기기 밖으로 나가지 않아 그대로 둠): 앱이 적은 주소·장소 검색어와 좌표를 서버를 거쳐 지도 사업자로 보낸다(저장 안 함). 데이터 보안 설문의 '주소'·'위치'·'앱 내 검색 기록' 답이 맞는지 확인한다. 일시적으로만 처리해도 설문에는 적어야 한다
- [x] **새 동네 알림이 들어간 첫 릴리스(39)** (2026-12-29 반영. 신고서 칸은 각각 500자까지): 스토어 설명(KO·EN)에 '새 동네 알림' 문단을 먼저 넣고, 앱 콘텐츠 > 민감한 앱 권한 > 위치 권한 신고서에 이 기능 하나만 적는다(영상 링크 필요). 데이터 보안의 '위치'는 그대로 '수집 안 함' — 위치가 휴대폰 밖으로 나가지 않는다
- [ ] (심사 전) 데이터 안전 섹션·콘텐츠 등급 설문

### 연락처·정책 (Play Console → 매장 등록정보 & 앱 콘텐츠)
- **연락처 이메일**: `paulyoo999@gmail.com`
  - 전체 설명 본문엔 이메일 미노출(위 §1 주의) — 이 필드에만 입력.
- **개인정보처리방침 URL**: `https://do.nulloongzi.com/privacy.html`
  - #22에서 커스텀 도메인(CNAME `do.nulloongzi.com`)으로 전환됨.
    **Play Console 값은 이미 이 주소로 저장돼 있다(2026-09-07 확인).** 이 문서가
    한동안 옛 `nulloongzi.github.io/...` 주소를 적어두고 있었을 뿐이다 —
    문서가 낡았다고 실물도 낡은 건 아니라는 사례. `docs/external-surfaces.md` 참고.
  - 함께 공개된 정책 문서: `/terms.html`(이용약관) · `/guidelines.html`(운영 기준) ·
    `/data-deletion.html`(데이터 삭제).
  - `null_oongzi-do` 레포 루트 `privacy.html`(시행일 2026-07-28), GitHub Pages 배포.
  - 소셜 로그인 수집 항목(구글/카카오/네이버 식별자)과 Firebase 처리위탁 반영본.
  - 빈 템플릿이던 `privacy.md`는 제거됨(커밋 `2362796`) — 옛 `.md` URL은 쓰지 말 것.

> 스샷/피처그래픽 갱신은 **GitHub Actions → Capture Assets → Run workflow**(수동 dispatch).
> 릴리즈 세트는 `release` 입력을 켠다. `[cap-release]` 같은 커밋 메시지 마커는 더 이상
> 동작하지 않는다 — #30에서 push 자동 트리거를 제거하고 dispatch 입력으로 옮겼다
> (dispatch 이벤트엔 `head_commit`이 없어 마커 조건이 영영 false가 된다).
> 피처 그래픽 소스: `assets/store/feature-graphic.html`(Chrome `--screenshot` 1024×500 렌더).

---

## 5. App Links (딥 링크) — 2026-09-15 해결

Play Console 이 "웹 도메인이 앱과 연결되어 있지 않아 딥 링크 1개가 작동하지 않을 수 있음"
을 띄웠던 건이다. **현재 상태: ✅ 도메인 소유권 확인됨 · 모든 링크 작동 중**
(콘솔 딥 링크 화면, 분석 기준 `14 (2.6.0)`).

원인이 두 겹이었고 둘 다 웹 레포(`null_oongzi-do`)에서 고쳤다.

1. **파일이 배포되지 않았다.** `.well-known/assetlinks.json` 은 2026-08-05 부터
   커밋돼 있었지만 URL 은 404 였다. GitHub Pages 는 기본으로 Jekyll 을 거치고,
   Jekyll 은 **점(`.`)으로 시작하는 디렉터리를 빌드 산출물에서 통째로 제외한다.**
   → 레포 루트에 빈 `.nojekyll` 을 두면 파일이 그대로 올라간다.
   커밋해두고 "배포됐다"고 믿기 쉬운 자리다.

2. **지문이 틀렸다.** 파일이 읽히게 된 뒤에도 검증은 계속 실패했다. 등록된 값이
   Play 앱 서명 키가 아니었기 때문이다.

지금 등록돼 있어야 하는 값 (`sha256_cert_fingerprints`):

| 키 | SHA-256 | 왜 필요한가 |
|---|---|---|
| Play 앱 서명 키 | `39:8F:07:A9:BB:46:…:47:7D` | 사용자가 스토어에서 받는 APK 가 이 키로 서명된다. **이게 없으면 검증이 통과하지 않는다.** |
| 업로드 키 | `52:57:06:75:CE:4E:…:6E:0A` | CI 가 AAB 에 찍는 키(`CN=sungwon yoo`). 로컬 빌드·내부 테스트로 깐 앱에서도 딥 링크가 잡히게 한다. |

앱 서명 키 값은 **Play Console → 테스트 및 출시 → 설정 → 앱 무결성 → 앱 서명** 에서
읽는다. '앱 서명 키 인증서' 의 지문 버튼은 클립보드 복사 전용이라 화면에 값이 안 뜨는데,
같은 페이지 하단의 **'디지털 애셋 링크 JSON' 스니펫**에 값이 그대로 들어 있다.

함께 지운 것: `6D:03:5A:A1:…:45:B0`. 2026-08-05 도메인 전환(웹 #46)에 설명 없이
들어왔고 Play Console 어디에도 없는 값이었다. 지문 하나는 "이 키로 서명된
`com.nulloongzi.nulloongzido` 는 이 도메인의 링크를 가로챌 수 있다" 는 허가라,
정체를 모르는 채로 남겨둘 이유가 없다.

### 확인 방법

```
curl -s "https://digitalassetlinks.googleapis.com/v1/statements:list?source.web.site=https://do.nulloongzi.com&relation=delegate_permission/common.handle_all_urls"
```

- `ERROR_CODE_FETCH_ERROR` / 404 → 1번 문제(파일이 안 올라감)
- statement 는 나오는데 지문이 다름 → 2번 문제
- **주의**: 이 API 는 결과를 10분~1시간 캐시한다(`maxAge`). 배포 직후 옛 값이 나오거나
  값이 오락가락하는 건 정상이다. **원본(main)이 맞는지부터 보고**, 캐시가 풀리길 기다린다.

키를 교체하면(앱 서명 키 업그레이드, 업로드 키 재발급) 이 파일도 같이 고쳐야 한다.
