#!/usr/bin/env bash
set -euo pipefail
G="$1"
role="$2"
action="$3"
name="$4"
script="${5:-res://tests/capture_sfx_native_studio.gd}"
timeout 150s xvfb-run -a -s '-screen 0 1280x720x24' "$G" --path . --resolution 960x540 --write-movie "$PWD/qa_sfx_movies/$name.avi" --fixed-fps 30 --quit-after 300 --script "$script" -- "role=$role" "action=$action" 2>&1 | tee "qa_sfx_movies/$name.log"
grep -F "PASS native SFX capture: $role $action" "qa_sfx_movies/$name.log"
if grep -E 'SCRIPT ERROR:|ERROR:' "qa_sfx_movies/$name.log"; then exit 1; fi
ffmpeg -hide_banner -loglevel error -y -i "qa_sfx_movies/$name.avi" -map 0:v:0 -map 0:a:0 -c:v libx264 -preset veryfast -crf 22 -pix_fmt yuv420p -c:a aac -b:a 128k -movflags +faststart "qa_sfx_movies/$name.mp4"
ffmpeg -hide_banner -i "qa_sfx_movies/$name.mp4" -vn -af volumedetect -f null - 2>"qa_sfx_movies/$name.audio.log"
python3 -c 'import re,sys; s=open(sys.argv[1]).read(); m=re.search(r"max_volume: (-?[0-9.]+) dB",s); assert m and float(m.group(1)) > -55, "missing or silent audio"' "qa_sfx_movies/$name.audio.log"
rm "qa_sfx_movies/$name.avi"
