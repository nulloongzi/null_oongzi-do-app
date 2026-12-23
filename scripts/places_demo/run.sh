#!/bin/bash
# 앱을 켜고 고르기 전 · 카드 누른 뒤 · 자가용으로 바꾼 뒤 화면을 찍는다
mkdir -p out
adb install -r "$APK_PATH"
adb shell settings put global hide_error_dialogs 1
adb logcat -c
adb shell monkey -p com.nulloongzi.nulloongzido -c android.intent.category.LAUNCHER 1 || true
sleep 60
adb exec-out screencap -p > out/1.png
adb shell input tap 300 2040; sleep 20
adb exec-out screencap -p > out/2.png
adb shell input tap 996 212; sleep 8
adb exec-out screencap -p > out/3.png
adb shell input tap 400 885; sleep 20
adb exec-out screencap -p > out/4.png
adb logcat -d | grep -E "flutter|FATAL|places map|DEMO" | tail -80 > out/log.txt
