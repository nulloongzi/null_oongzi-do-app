#!/usr/bin/env bash
# 새 동네 알림 확인 + 구글 심사용 시연 영상 (에뮬레이터, .github/workflows/near-alert-demo.yml).
#
# 산에서 알림을 켜고 앱을 닫은 뒤 강남으로 옮겨 머물면 알림이 오는지 본다. 알림이 안 오면 실패한다.
# PLACE=many 이면 강남(한 곳) 대신 동대문(여러 곳)으로 옮겨, 알림을 누르면 목록이 뜨는지 본다.
# 앱은 NEAR_DWELL_MIN=1 로 빌드한 것(스토어 빌드는 30분). 화면은 에뮬레이터 언어대로 영어.
set -euo pipefail

APK="${APK_PATH:?APK_PATH env 필요}"
OUT="${OUT_DIR:-near-alert-demo}"
PLACE="${PLACE:-one}"
if [ "$PLACE" = many ]; then TO="127.0142 37.5735"; else TO="127.0276 37.4979"; fi
APP=com.nulloongzi.nulloongzido
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$OUT"
rm -f "$OUT/marks.txt"

log() { echo "▶ $*"; }
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
tap() { python3 "$HERE/tap.py" "$@"; } # tap <초> <글자…> — 하나라도 보이면 누른다

# 위치는 한 번이 아니라 계속 들어와야 '머문다'고 본다
echo "128.9 36.9" > "$OUT/.geo"
( while [ -f "$OUT/.geo" ]; do adb emu geo fix $(cat "$OUT/.geo") >/dev/null 2>&1 || true; sleep 3; done ) &
GEO=$!
# 플레이 서비스가 구역과 위치를 어떻게 보고 있는지(원인 찾기용)
state() {
  { echo "== $1"; date
    adb shell dumpsys activity service com.google.android.gms/com.google.android.location.internal.GoogleLocationManagerService \
      | grep -i -A12 "geofenc" | head -120
    adb shell dumpsys location | grep -E "last location|ProviderRequest\[" | head -20
  } >> "$OUT/state.txt" 2>&1 || true
}
cleanup() {
  state "끝"
  rm -f "$OUT/.geo"; kill "$GEO" 2>/dev/null || true
  shot last || true
  adb logcat -d > "$OUT/logcat.txt" 2>/dev/null || true
}
trap cleanup EXIT

# 심사 영상에 남길 순간(녹화를 시작하고 몇 초째인지). cut.sh 가 이 둘레만 이어 붙인다
mark() { echo "$1 $(awk "BEGIN{print $(date +%s.%N)-$REC_AT}") ${2:-}" >> "$OUT/marks.txt"; }
record() { adb shell screenrecord --size 720x1600 --bit-rate 6000000 "/sdcard/$1.mp4" & REC=$!; REC_AT=$(date +%s.%N); sleep 1; }
stop_record() { adb shell pkill -INT screenrecord || true; wait "$REC" || true; sleep 1; adb pull "/sdcard/$1.mp4" "$OUT/$1.mp4" >/dev/null; }

adb logcat -G 16M || true
adb shell settings put global hide_error_dialogs 1
adb shell svc power stayon true
adb shell cmd location set-location-enabled true || true
adb install -r "$APK" >/dev/null
adb shell am start -W -n "$APP/.MainActivity" >/dev/null

log "지도를 열 때의 '내 위치' 권한"
tap 90 "While using the app"
sleep 12
shot 1-map

log "켜기: 안내 → 권한 → 켜짐"
record a
tap 40 "🍚 Room for one more?*"; mark a
sleep 1
tap 20 "Get alerts"; mark a 6 # 안내 문구를 읽을 시간
sleep 6
shot 2-disclosure
tap 20 "Agree and turn on"; mark a
tap 30 "Allow all the time"; mark a
sleep 2
tap 10 "Allow all the time" # 화면이 열리는 중에 누르면 안 먹을 때가 있다. 이미 골랐으면 그대로다
sleep 1
shot 3-permission
adb shell input keyevent KEYCODE_BACK
tap 30 "Allow"; mark a
tap 60 --see "Alerts are on"; mark a
shot 4-on
sleep 2
adb shell input keyevent KEYCODE_HOME
sleep 2
stop_record a

log "앱을 닫고 새 동네로 이동"
# 방금 나온 앱은 바로 안 닫힐 때가 있어 닫힐 때까지 되풀이한다
for _ in $(seq 30); do
  adb shell am kill "$APP"; sleep 2
  adb shell pidof "$APP" >/dev/null || break
done
if adb shell pidof "$APP" >/dev/null; then echo "::error::앱이 닫히지 않았습니다"; exit 1; fi
echo "앱이 닫혔음"
state "앱을 닫은 뒤"
START=$(date +%s)
echo "$TO" > "$OUT/.geo"

# 에뮬레이터에는 와이파이·기지국 위치가 없어, 아무 앱도 위치를 안 쓰면 플레이 서비스가 옮긴 줄 모른다.
# 새 동네에서 구글 지도를 보는 사람처럼 지도를 켜 둔다. 누룽지도는 계속 닫혀 있다.
MAPS=com.google.android.apps.maps
for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION POST_NOTIFICATIONS; do
  adb shell pm grant "$MAPS" "android.permission.$p" || true
done
adb shell monkey -p "$MAPS" -c android.intent.category.LAUNCHER 1 >/dev/null 2>&1 || echo "구글 지도 없음"
sleep 15
tap 5 "Skip" "SKIP" "Got it" "No thanks" "Not now" || true
shot 4-maps

record b
SINCE=$(date +%s)
CHECKED=$SINCE
MOCK=
until adb shell dumpsys notification --noredact | grep -q "volleyball near here"; do
  NOW=$(date +%s)
  if [ $((NOW - START)) -gt 900 ]; then
    echo "::error::15분 동안 알림이 오지 않았습니다"; adb shell dumpsys location | tail -80; exit 1
  fi
  if [ $((NOW - CHECKED)) -gt 60 ]; then CHECKED=$NOW; state "$((NOW - START))초"; fi
  # 그래도 모르면 기지국 위치를 흉내 낸다
  if [ -z "$MOCK" ] && [ $((NOW - START)) -gt 360 ]; then
    MOCK=1; echo "네트워크 위치 흉내"
    adb shell appops set com.android.shell android:mock_location allow || true
    adb shell cmd location providers add-test-provider network || true
    adb shell cmd location providers set-test-provider-enabled network true || true
  fi
  if [ -n "$MOCK" ]; then
    adb shell cmd location providers set-test-provider-location network --location "${TO#* },${TO% *}" --accuracy 30 || true
  fi
  # screenrecord 는 3분까지라 다시 시작한다
  if [ $((NOW - SINCE)) -gt 150 ]; then stop_record b; sed -i '/^b /d' "$OUT/marks.txt"; record b; SINCE=$NOW; fi
  sleep 1
done
echo "도착하고 $(( $(date +%s) - START ))초 만에 알림"
mark b
sleep 2
adb shell cmd statusbar expand-notifications
sleep 3
shot 5-notice
tap 20 "There's volleyball near here"; mark b 1
sleep 14
mark b
shot 6-opened
if [ "$PLACE" = many ]; then
  # 알림 제목과 목록 제목이 같다. 목록은 앱 안(알림창이 닫힌 뒤)에서 보여야 한다
  tap 30 --see "There's volleyball near here"
  tap 10 "RYZE*"
  sleep 6
  shot 7-picked
fi
stop_record b

log "확인 끝"
