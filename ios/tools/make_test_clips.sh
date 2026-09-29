#!/bin/zsh
# Generates synthetic batting-style test videos (needs ffmpeg) and adds them to a simulator's
# Photos library, so the "Choose from library" flow can be tried without real footage.
# Usage: ios/tools/make_test_clips.sh ["iPhone 18 Pro"]
set -euo pipefail
SIM=${1:-"iPhone 18 Pro"}
OUT=${TMPDIR:-/tmp}crick-routes-clips
mkdir -p "$OUT"

command -v ffmpeg >/dev/null || { echo "ffmpeg not found — brew install ffmpeg"; exit 1; }

make_clip() { # name fps seconds
  ffmpeg -y -loglevel error -f lavfi -i "color=c=0x163d24:s=1280x720:r=$2:d=$3" -vf "\
drawbox=x=440:y=0:w=400:h=720:color=0x8a7448:t=fill,\
drawbox=x=600:y=600:w=80:h=6:color=white:t=fill,\
drawbox=x=612:y=520:w=8:h=80:color=0xf2efe6:t=fill,drawbox=x=636:y=520:w=8:h=80:color=0xf2efe6:t=fill,drawbox=x=660:y=520:w=8:h=80:color=0xf2efe6:t=fill,\
drawbox=x='if(lt(mod(t\,12)\,1.2)\,630+sin(t)*40\,-50)':y='if(lt(mod(t\,12)\,1.2)\,20+mod(t\,12)*480\,-50)':w=20:h=20:color=0xd23b2f:t=fill" \
    -c:v libx264 -preset veryfast -crf 32 -pix_fmt yuv420p -movflags +faststart "$OUT/$1"
}

make_clip nets-30fps.mp4 30 180          # standard phone video → "pitch map approximate"
make_clip nets-slowmo-120fps.mp4 120 150 # slow-mo → best case
make_clip too-short.mp4 30 15            # blocked by the quality check

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl addmedia "$SIM" "$OUT"/nets-30fps.mp4 "$OUT"/nets-slowmo-120fps.mp4 "$OUT"/too-short.mp4
echo "Added 3 test clips to $SIM's Photos library."
