#!/bin/bash
# Re-renders the shipped app icon and launch mark (macOS, Xcode command-line tools, python3 + Pillow).
#   bash design/app-icon/render.sh
# Writes into ios/CrickRoutes/Assets.xcassets (AppIcon, LaunchMark) and design/app-icon/small-sizes.jpg.
# Build files go to $TMPDIR/cr-icon and are deleted at the end.
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ASSETS="$HERE/../../ios/CrickRoutes/Assets.xcassets"
WORK="${TMPDIR:-/tmp/}cr-icon"
mkdir -p "$WORK/out"

swiftc -O -module-cache-path "$WORK/mc" "$HERE/../brainstorm/icon-generators/IconMarks.swift" "$HERE/main.swift" -o "$WORK/render"
"$WORK/render" "$WORK/out"

python3 - "$WORK/out" "$ASSETS" "$HERE" <<'PY'
import sys, os
from PIL import Image
out, assets, here = sys.argv[1:4]
icon = os.path.join(assets, "AppIcon.appiconset")
launch = os.path.join(assets, "LaunchMark.imageset")
# The normal icon must be opaque RGB (the App Store rejects an alpha channel).
Image.open(os.path.join(out, "AppIcon.png")).convert("RGB").save(os.path.join(icon, "AppIcon.png"), optimize=True)
# Dark: the mark on clear (the system draws the dark ground). Tinted: greyscale with alpha,
# which the system colours.
Image.open(os.path.join(out, "AppIcon-dark.png")).convert("RGBA").save(os.path.join(icon, "AppIcon-dark.png"), optimize=True)
Image.open(os.path.join(out, "AppIcon-tinted.png")).convert("LA").save(os.path.join(icon, "AppIcon-tinted.png"), optimize=True)
for s in ("2x", "3x"):
    Image.open(os.path.join(out, f"LaunchMark@{s}.png")).convert("RGBA").save(os.path.join(launch, f"LaunchMark@{s}.png"), optimize=True)
Image.open(os.path.join(out, "small-sizes.jpg")).save(os.path.join(here, "small-sizes.jpg"), quality=80, optimize=True)
for d in (icon, launch):
    for f in sorted(os.listdir(d)):
        p = os.path.join(d, f)
        print(f"{os.path.getsize(p)//1024:5d} KB  {p}")
PY
rm -rf "$WORK"
