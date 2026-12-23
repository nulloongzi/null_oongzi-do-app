#!/usr/bin/env bash
# demo.sh 가 찍은 a.mp4(켜기) · b.mp4(알림)를 이어 30초 안쪽 심사용 영상으로 만든다.
# 사용: cut.sh <폴더>   (ffmpeg 필요)
set -euo pipefail
cd "$1"
ffmpeg -v error -y -i a.mp4 -ss "$(cat cut.txt)" -i b.mp4 -filter_complex \
  "[0:v]fps=30,setpts=PTS-STARTPTS[a];[1:v]fps=30,setpts=PTS-STARTPTS[b];[a][b]concat=n=2:v=1[v]" \
  -map "[v]" -c:v libx264 -crf 18 -pix_fmt yuv420p joined.mp4
LEN=$(ffmpeg -i joined.mp4 2>&1 | sed -n 's/.*Duration: 00:\([0-9]*\):\([0-9.]*\),.*/\1 \2/p' | awk '{print $1*60+$2}')
RATE=$(awk "BEGIN{r=$LEN/29; print (r>1)?r:1}")
ffmpeg -v error -y -i joined.mp4 -vf "setpts=PTS/$RATE" -r 30 -c:v libx264 -crf 23 -pix_fmt yuv420p near-alert-demo.mp4
echo "영상 ${LEN}초 → 속도 ${RATE}배"
