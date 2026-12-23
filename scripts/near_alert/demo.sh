#!/usr/bin/env bash
# 새 동네 알림 확인 + 구글 심사용 시연 영상 (에뮬레이터, .github/workflows/near-alert-demo.yml).
#
# 산에서 알림을 켜고 앱을 닫은 뒤 강남으로 옮겨 머물면 알림이 오는지 본다. 알림이 안 오면 실패한다.
# 앱은 NEAR_DWELL_MIN=1 로 빌드한 것(스토어 빌드는 30분). 화면은 에뮬레이터 언어대로 영어.
set -euo pipefail

APK="${APK_PATH:?APK_PATH env 필요}"
OUT="${OUT_DIR:-near-alert-demo}"
APP=com.nulloongzi.nulloongzido
HERE="$(cd "$(dirname "$0")" && pwd)"
mkdir -p "$OUT"

log() { echo "▶ $*"; }
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
tap() { python3 "$HERE/tap.py" "$@"; } # tap <초> <글자…> — 하나라도 보이면 누른다

# 위치는 한 번이 아니라 계속 들어와야 '머문다'고 본다
echo "128.9 36.9" > "$OUT/.geo"
( while [ -f "$OUT/.geo" ]; do adb emu geo fix $(cat "$OUT/.geo") >/dev/null 2>&1 || true; sleep 3; done ) &
GEO=$!
cleanup() {
  rm -f "$OUT/.geo"; kill "$GEO" 2>/dev/null || true
  shot last || true
  adb logcat -d -t 4000 > "$OUT/logcat.txt" 2>/dev/null || true
}
trap cleanup EXIT

record() { adb shell screenrecord --size 720x1600 --bit-rate 6000000 "/sdcard/$1.mp4" & REC=$!; sleep 1; }
stop_record() { adb shell pkill -INT screenrecord || true; wait "$REC" || true; sleep 1; adb pull "/sdcard/$1.mp4" "$OUT/$1.mp4" >/dev/null; }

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
tap 40 "New area alerts"
sleep 6
shot 2-disclosure
tap 20 "Agree and turn on"
tap 30 "Allow all the time"
sleep 2
shot 3-permission
adb shell input keyevent KEYCODE_BACK
tap 30 "Allow"
tap 60 --see "Alerts are on"
shot 4-on
sleep 2
adb shell input keyevent KEYCODE_HOME
sleep 2
stop_record a

log "앱을 닫고 강남으로 이동"
adb shell am kill "$APP"; sleep 2
echo "앱 프로세스: $(adb shell pidof "$APP" || echo 없음)"
START=$(date +%s)
echo "127.0276 37.4979" > "$OUT/.geo"

record b
SINCE=$START
until adb shell dumpsys notification --noredact | grep -q "volleyball near here"; do
  NOW=$(date +%s)
  if [ $((NOW - START)) -gt 900 ]; then
    echo "::error::15분 동안 알림이 오지 않았습니다"; adb shell dumpsys location | tail -80; exit 1
  fi
  # screenrecord 는 3분까지라 다시 시작한다
  if [ $((NOW - SINCE)) -gt 150 ]; then stop_record b; record b; SINCE=$NOW; fi
  sleep 1
done
echo "도착하고 $(( $(date +%s) - START ))초 만에 알림"
ARRIVED=$(( $(date +%s) - SINCE ))
sleep 2
adb shell cmd statusbar expand-notifications
sleep 3
shot 5-notice
tap 20 "volleyball near here"
sleep 12
shot 6-opened
stop_record b

log "30초로 자르기"
# 기다리는 동안은 자른다: 켜기 전체 + 알림이 오기 3초 전부터
CUT=$(( ARRIVED > 3 ? ARRIVED - 3 : 0 ))
ffmpeg -v error -y -i "$OUT/a.mp4" -ss "$CUT" -i "$OUT/b.mp4" -filter_complex \
  "[0:v]fps=30,setpts=PTS-STARTPTS[a];[1:v]fps=30,setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1[v]" \
  -map "[v]" -c:v libx264 -pix_fmt yuv420p "$OUT/joined.mp4"
LEN=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$OUT/joined.mp4")
RATE=$(python3 -c "print(max(1, $LEN / 29))")
ffmpeg -v error -y -i "$OUT/joined.mp4" -vf "setpts=PTS/$RATE" -r 30 -c:v libx264 -crf 23 -pix_fmt yuv420p "$OUT/near-alert-demo.mp4"
echo "영상 ${LEN}초 → 속도 ${RATE}배"
log "확인 끝"
