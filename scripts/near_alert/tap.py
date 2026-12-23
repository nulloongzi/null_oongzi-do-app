"""tap.py <초> [--see] <글자…> — 화면에서 글자를 찾아 누른다(--see 는 보이는지만). 못 찾으면 실패."""
import re
import subprocess
import sys
import time

limit = float(sys.argv[1])
see = sys.argv[2] == "--see"
words = sys.argv[3 if see else 2:]
end = time.time() + limit
texts = []


def adb(*args):
    return subprocess.run(["adb", *args], capture_output=True, text=True).stdout


while time.time() < end:
    adb("shell", "uiautomator", "dump", "/sdcard/ui.xml")
    nodes = re.findall(r"<node [^>]*>", adb("shell", "cat", "/sdcard/ui.xml"))
    texts = []
    found = []
    for n in nodes:
        attr = dict(re.findall(r'([\w-]+)="([^"]*)"', n))
        for label in (attr.get("text", ""), attr.get("content-desc", "")):
            if not label:
                continue
            texts.append(label)
            for w in words:
                # 딱 맞는 글자를 먼저 고른다("Allow" 가 "Don't allow" 를 누르지 않게)
                if label == w:
                    found.append((0, attr["bounds"], label))
                elif len(w) > 8 and w in label:
                    found.append((1, attr["bounds"], label))
    if found:
        _, bounds, label = min(found)
        if not see:
            x1, y1, x2, y2 = map(int, re.findall(r"\d+", bounds))
            adb("shell", "input", "tap", str((x1 + x2) // 2), str((y1 + y2) // 2))
        print(f"  {'보임' if see else '누름'}: {label[:60]!r}")
        sys.exit(0)
    time.sleep(1)

print(f"::error::{limit:.0f}초 동안 {words} 를 찾지 못했습니다. 화면의 글자: {texts}")
sys.exit(1)
