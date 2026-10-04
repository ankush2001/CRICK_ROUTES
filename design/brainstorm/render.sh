#!/bin/bash
# Re-renders every brainstorm image from code (macOS, Xcode command-line tools, python3 + Pillow).
#   bash design/brainstorm/render.sh
# Build files go to $TMPDIR/cr-design and are deleted at the end.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
WORK="${TMPDIR:-/tmp/}cr-design"
mkdir -p "$WORK/out"

swiftc -O -module-cache-path "$WORK/mc" "$HERE/icon-generators/IconMarks.swift" "$HERE/icon-generators/main.swift" -o "$WORK/icons"
swiftc -O -module-cache-path "$WORK/mc" "$HERE/icon-generators/IconMarks.swift" "$HERE/screen-generators/main.swift" -o "$WORK/screens"
"$WORK/icons" "$WORK/out"
"$WORK/screens" "$WORK/out"

# Icon masters: opaque RGB (the App Store rejects an alpha channel). Screens: palette PNGs to keep
# the folder small. Previews are already JPEG.
python3 - "$WORK/out" "$HERE" <<'EOF'
import sys, os, glob, shutil
from PIL import Image
out, here = sys.argv[1], sys.argv[2]
for f in glob.glob(os.path.join(out, "*")):
    name = os.path.basename(f)
    dest = os.path.join(here, "icons" if name.startswith("icon") else "opening", name)
    if name.endswith(".png") and name.startswith("icon"):
        Image.open(f).convert("RGB").save(dest, optimize=True)
    elif name.endswith(".png"):
        Image.open(f).convert("RGB").quantize(colors=256, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).save(dest, optimize=True)
    else:
        shutil.copy(f, dest)
    print(f"{os.path.getsize(dest)//1024:5d} KB  {dest}")
EOF
rm -rf "$WORK"
du -sh "$HERE"
