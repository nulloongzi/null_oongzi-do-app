#!/usr/bin/env bash
# demo.sh 가 찍은 a.mp4(켜기) · b.mp4(알림)에서 누르는 순간 둘레만 이어 30초 안쪽 심사용 영상으로 만든다.
# 사용: cut.sh <폴더>   (ffmpeg 필요)
set -euo pipefail
cd "$1"
python3 - <<'PY'
import subprocess

BEFORE, AFTER, LIMIT = 2.0, 3.0, 27.0  # 끝 장면을 2초 더 보여 주므로 합쳐 29초
parts = []
for line in open("marks.txt"):
    name, at = line.split()
    start, end = max(0.0, float(at) - BEFORE), float(at) + AFTER
    if parts and parts[-1][0] == name and start <= parts[-1][2]:
        parts[-1][2] = end
    else:
        parts.append([name, start, end])
total = sum(e - s for _, s, e in parts)
rate = max(1.0, total / LIMIT)
used = {n: sum(p[0] == n for p in parts) for n in "ab"}
graph = "".join(
    f"[{i}:v]fps=30,split={used[n]}" + "".join(f"[{n}{k}]" for k in range(used[n])) + ";"
    for i, n in enumerate("ab")
)
seen = {"a": 0, "b": 0}
for i, (n, s, e) in enumerate(parts):
    graph += f"[{n}{seen[n]}]trim={s:.2f}:{e:.2f},setpts=(PTS-STARTPTS)/{rate:.4f}[v{i}];"
    seen[n] += 1
graph += "".join(f"[v{i}]" for i in range(len(parts))) + f"concat=n={len(parts)}:v=1,tpad=stop_mode=clone:stop_duration=2[v]"
subprocess.run(
    ["ffmpeg", "-v", "error", "-y", "-i", "a.mp4", "-i", "b.mp4", "-filter_complex", graph,
     "-map", "[v]", "-r", "30", "-c:v", "libx264", "-crf", "20", "-pix_fmt", "yuv420p",
     "near-alert-demo.mp4"],
    check=True,
)
print(f"장면 {len(parts)}개 {total:.1f}초, 속도 {rate:.2f}배")
PY
