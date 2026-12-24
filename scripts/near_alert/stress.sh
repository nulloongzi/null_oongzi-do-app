#!/usr/bin/env bash
# 앱을 완전히 닫았다 켜기를 되풀이해 꺼지는 횟수를 센다(에뮬레이터).
# 여러 곳 알림을 누른 것과 같은 링크로 켜기(link) · 그냥 켜기(plain)를 번갈아 ROUNDS 번씩.
set -euo pipefail

APK="${APK_PATH:?APK_PATH env 필요}"
OUT="${OUT_DIR:-near-alert-demo}"
ROUNDS="${ROUNDS:-20}"
KINDS="${KINDS:-link plain}"
APP=com.nulloongzi.nulloongzido
LINK="https://do.nulloongzi.com/?near=spot%3AUeNj1yBYKGswrCLYGczf%2Cclub%3A5ulvnuy7ex0i%2Cclub%3Aaac1aec9129f"
mkdir -p "$OUT"

adb logcat -G 16M || true
adb install -r "$APK" >/dev/null
adb shell pm grant "$APP" android.permission.ACCESS_FINE_LOCATION
adb shell pm grant "$APP" android.permission.ACCESS_COARSE_LOCATION
adb shell settings put global hide_error_dialogs 1

declare -A crash=([link]=0 [plain]=0)
for i in $(seq "$ROUNDS"); do
  for kind in $KINDS; do
    adb logcat -c || true
    if [ "$kind" = link ]; then
      adb shell "am start -S -W -a android.intent.action.VIEW -d '$LINK' -n $APP/.MainActivity" >/dev/null
    else
      adb shell am start -S -W -n "$APP/.MainActivity" >/dev/null
    fi
    sleep 11
    if adb logcat -d | grep -q "FATAL EXCEPTION"; then
      crash[$kind]=$((crash[$kind] + 1))
      adb logcat -d | grep -E "E AndroidRuntime" | head -8 >> "$OUT/crashes.txt"
    fi
    [ "$i" = 1 ] && adb exec-out screencap -p > "$OUT/stress-$kind.png"
  done
done
echo "꺼진 횟수(각 ${ROUNDS}번): 알림 링크 ${crash[link]}, 그냥 켜기 ${crash[plain]}" | tee "$OUT/stress.txt"
[ $((crash[link] + crash[plain])) = 0 ]
