#!/usr/bin/env python3
"""Crick Routes evaluation labeller (Vision Lab, Nia). Mac only.

Labels a clip's deliveries by hand, frame by frame, into `<clip>.labels.json` NEXT TO THE CLIP.
The label file and the clip are never committed (docs/ML.md §4, §5). Format: labels.schema.json.

Needs ffmpeg/ffprobe (Homebrew). The GUI also needs tkinter and Pillow (both in Homebrew Python).

  label.py init  CLIP --camera BEHIND_BOWLER --hand RIGHT --bowler PACE [--by NAME]
  label.py gui   CLIP                           step frame by frame, tap the labels, autosaves
  label.py sheet CLIP --at SECONDS [--count 24] [--every 1] [--crop x0,y0,x1,y1] [--cols 6] [--cell 240] --out FILE.jpg
  label.py add   CLIP --release FRAME           add a delivery (ids d1, d2, ... in time order)
  label.py set   CLIP DELIVERY FIELD VALUE      e.g. set clip.mov d3 headMoved NO
  label.py bounce CLIP DELIVERY FRAME U V | NOT_VISIBLE | CANT_TELL
  label.py check CLIP                           validate; exit 1 on problems
  label.py show  CLIP

Frames are numbered from presentation time: frame = round(seconds x fps), fps being the clip's
nominal rate (240 for the founder's clip). Pixels are in the upright frame (portrait 1080 x 1920
for a phone held upright), the same as the calibration taps. `CANT_TELL` is always allowed.
"""
from __future__ import annotations

import argparse
import datetime as _dt
import json
import re
import subprocess
import sys
from pathlib import Path

SCHEMA_ID = "crickroutes.eval-labels"
VERSION = 1
CANT = "CANT_TELL"
CHOICES = {
    "firstMovement": ["FORWARD", "BACK", "NONE", CANT],
    "headMoved": ["YES", "NO", CANT],
    "balanceAtContact": ["BALANCED", "FALLING_AWAY", CANT],
    "lengthBand": ["YORKER", "FULL", "GOOD", "BACK_OF_LENGTH", "SHORT", CANT],
}
TAPS = ["nearStumps", "nearCreaseLeft", "nearCreaseRight", "farStumps", "farCreaseLeft", "farCreaseRight",
        "nearStumpsTop", "farStumpsTop"]
SETUP = {
    "cameraPosition": ["SIDE_ON_OFF", "SIDE_ON_LEG", "BEHIND_BOWLER", "BEHIND_BATTER"],
    "battingHand": ["RIGHT", "LEFT"],
    "bowlerType": ["PACE", "SPIN", "MACHINE"],
}


# ---------------------------------------------------------------- label file

def labels_path(clip: Path) -> Path:
    return clip.with_name(clip.name + ".labels.json")


def probe(clip: Path) -> dict:
    out = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                          "stream=width,height,r_frame_rate:stream_side_data=rotation", "-of", "json", str(clip)],
                         check=True, capture_output=True, text=True).stdout
    s = json.loads(out)["streams"][0]
    num, den = (int(x) for x in s["r_frame_rate"].split("/"))
    w, h = s["width"], s["height"]
    rot = next((abs(int(d.get("rotation", 0))) for d in s.get("side_data_list", []) if "rotation" in d), 0)
    if rot in (90, 270):
        w, h = h, w
    return {"file": clip.name, "fps": round(num / den, 3), "width": w, "height": h}


def new_file(clip_info: dict, camera: str, hand: str, bowler: str, by: str) -> dict:
    return {
        "schema": SCHEMA_ID, "version": VERSION, "clip": clip_info,
        "setup": {"cameraPosition": camera, "battingHand": hand, "bowlerType": bowler,
                  "captureProfile": "TRIPOD_NETS", "mode": "NETS"},
        "calibrations": [],
        "labelling": {"by": by, "date": _dt.date.today().isoformat(), "reviewedByFounder": False,
                      "blind": True, "notes": ""},
        "deliveries": [],
    }


def load(path: Path) -> dict:
    doc = json.loads(path.read_text())
    problems = check(doc)
    if any(p.startswith("fatal:") for p in problems):
        raise SystemExit("\n".join(problems))
    return doc


def save(path: Path, doc: dict) -> None:
    doc["deliveries"].sort(key=lambda d: d["releaseFrame"] if isinstance(d["releaseFrame"], int) else 1 << 40)
    path.write_text(json.dumps(doc, indent=1) + "\n")


def check(doc: dict) -> list[str]:
    """Problems with a label file; ones starting 'fatal:' mean it can't be read at all."""
    if doc.get("schema") != SCHEMA_ID:
        return [f"fatal: not a label file (schema {doc.get('schema')!r})"]
    if doc.get("version") != VERSION:
        return [f"fatal: label version {doc.get('version')} (this tool reads {VERSION})"]
    out = []
    for k in ("fps", "width", "height"):
        if not isinstance(doc.get("clip", {}).get(k), (int, float)):
            out.append(f"clip.{k} missing")
    for k, allowed in SETUP.items():
        if doc.get("setup", {}).get(k) not in allowed:
            out.append(f"setup.{k} must be one of {allowed}")
    for i, c in enumerate(doc.get("calibrations", [])):
        missing = [t for t in TAPS[:6] if not (isinstance(c.get("taps", {}).get(t), list) and len(c["taps"][t]) == 2)]
        if missing:
            out.append(f"calibrations[{i}] missing taps {missing}")
    ids = set()
    for d in doc.get("deliveries", []):
        tag = d.get("id", "?")
        if tag in ids:
            out.append(f"{tag}: duplicate id")
        ids.add(tag)
        if not (isinstance(d.get("releaseFrame"), int) or d.get("releaseFrame") == CANT):
            out.append(f"{tag}: releaseFrame must be a frame number or {CANT}")
        b = d.get("bounce", CANT)
        if isinstance(b, dict):
            if not all(isinstance(b.get(k), (int, float)) for k in ("frame", "u", "v")):
                out.append(f"{tag}: bounce needs frame, u and v")
            elif isinstance(d.get("releaseFrame"), int) and b["frame"] <= d["releaseFrame"]:
                out.append(f"{tag}: bounce frame is not after the release")
        elif b not in ("NOT_VISIBLE", CANT):
            out.append(f"{tag}: bounce must be {{frame,u,v}}, NOT_VISIBLE or {CANT}")
        for field, allowed in CHOICES.items():
            if d.get(field, CANT) not in allowed:
                out.append(f"{tag}: {field} must be one of {allowed}")
        if d.get("lengthM") is not None and not isinstance(d["lengthM"], (int, float)):
            out.append(f"{tag}: lengthM (tape-mark ground truth) must be a number or null")
    return out


def blank_delivery(release) -> dict:
    return {"id": "", "releaseFrame": release, "bounce": CANT, "firstMovement": CANT, "headMoved": CANT,
            "balanceAtContact": CANT, "lengthBand": CANT, "lengthM": None, "notes": ""}


def renumber(doc: dict) -> None:
    doc["deliveries"].sort(key=lambda d: d["releaseFrame"] if isinstance(d["releaseFrame"], int) else 1 << 40)
    for i, d in enumerate(doc["deliveries"], 1):
        d["id"] = f"d{i}"


def set_field(doc: dict, delivery: str, field: str, value: str) -> None:
    d = next((x for x in doc["deliveries"] if x["id"] == delivery), None)
    if d is None:
        raise SystemExit(f"no delivery {delivery}")
    if field == "releaseFrame":
        d[field] = value if value == CANT else int(value)
    elif field == "lengthM":
        d[field] = None if value in ("", "null") else float(value)
    elif field == "notes":
        d[field] = value
    elif field in CHOICES:
        if value not in CHOICES[field]:
            raise SystemExit(f"{field} must be one of {CHOICES[field]}")
        d[field] = value
    else:
        raise SystemExit(f"unknown field {field}")


# ---------------------------------------------------------------- frames (ffmpeg)

def decode(clip: Path, start: float, count: int, crop=None, scale_w=None, diff=False):
    """`count` frames from `start` seconds: [(seconds, PIL.Image)]. Upright, optionally cropped and scaled.
    `diff` shows each frame's difference from the one before, brightened: a moving ball stands out."""
    from PIL import Image
    filters = []
    if crop:
        x0, y0, x1, y1 = crop
        filters.append(f"crop={x1 - x0}:{y1 - y0}:{x0}:{y0}")
    if diff:
        filters.append("format=gray,tblend=all_mode=difference,lutyuv=y=min(val*6\\,255)")
    if scale_w:
        filters.append(f"scale={scale_w}:-2")
    filters.append("showinfo")
    cmd = ["ffmpeg", "-v", "info", "-copyts", "-ss", f"{max(0.0, start):.4f}", "-i", str(clip), "-frames:v", str(count),
           "-vf", ",".join(filters), "-f", "rawvideo", "-pix_fmt", "rgb24", "-"]
    p = subprocess.run(cmd, capture_output=True, check=True)
    sizes = re.findall(r"Stream #0:0.*?Video: rawvideo.*?, (\d+)x(\d+)", p.stderr.decode(errors="replace"))
    w, h = (int(x) for x in sizes[-1])
    times = [float(t) for t in re.findall(r"pts_time:([0-9.]+)", p.stderr.decode(errors="replace"))]
    n = len(p.stdout) // (w * h * 3)
    return [(times[i] if i < len(times) else start, Image.frombytes("RGB", (w, h), p.stdout[i * w * h * 3:(i + 1) * w * h * 3]))
            for i in range(n)]


def contact_sheet(clip: Path, at: float, count: int, every: int, crop, cols: int, cell: int, fps: float, out: Path,
                  diff: bool = False) -> None:
    from PIL import Image, ImageDraw
    frames = decode(clip, at, count * every, crop=crop, diff=diff)[::every]
    first = frames[0][1]
    ch = round(cell * first.height / first.width)
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell, rows * ch), "black")
    draw = ImageDraw.Draw(sheet)
    for i, (t, im) in enumerate(frames):
        x, y = (i % cols) * cell, (i // cols) * ch
        sheet.paste(im.resize((cell, ch)), (x, y))
        draw.rectangle([x, y, x + 92, y + 14], fill="black")
        draw.text((x + 2, y + 1), f"f{round(t * fps)} {t:.3f}", fill="yellow")
    sheet.save(out, quality=92)
    print(f"{out}: {len(frames)} frames from f{round(frames[0][0] * fps)} to f{round(frames[-1][0] * fps)}")


# ---------------------------------------------------------------- GUI

def gui(clip: Path) -> None:  # pragma: no cover - interactive
    import tkinter as tk
    from PIL import ImageTk

    path = labels_path(clip)
    doc = load(path)
    fps = float(doc["clip"]["fps"])
    W, H = doc["clip"]["width"], doc["clip"]["height"]
    view_h = 900
    view_w = round(view_h * W / H) // 2 * 2
    scale = view_w / W
    state = {"frame": doc["deliveries"][0]["releaseFrame"] if doc["deliveries"] and isinstance(doc["deliveries"][0]["releaseFrame"], int) else 0,
             "cache": {}, "sel": 0 if doc["deliveries"] else None, "mode": None, "photo": None, "zoom": None}

    root = tk.Tk()
    root.title(f"Label {clip.name}")
    canvas = tk.Canvas(root, width=view_w, height=view_h, bg="black")
    canvas.grid(row=0, column=0, rowspan=30)
    status = tk.StringVar()
    tk.Label(root, textvariable=status, anchor="w", justify="left", font=("Menlo", 12)).grid(row=0, column=1, sticky="w")
    vars_ = {f: tk.StringVar(value=CANT) for f in CHOICES}
    note = tk.StringVar()

    def current():
        return doc["deliveries"][state["sel"]] if state["sel"] is not None and doc["deliveries"] else None

    def persist():
        save(path, doc)

    def frame_image(f):
        if f not in state["cache"]:
            if len(state["cache"]) > 400:
                state["cache"].clear()
            for t, im in decode(clip, f / fps, 48, scale_w=view_w):
                state["cache"][round(t * fps)] = im
        return state["cache"].get(f) or state["cache"][min(state["cache"], key=lambda k: abs(k - f))]

    def refresh():
        f = state["frame"]
        im = frame_image(f)
        state["photo"] = ImageTk.PhotoImage(im)
        canvas.delete("all")
        canvas.create_image(0, 0, anchor="nw", image=state["photo"])
        d = current()
        if d and isinstance(d.get("bounce"), dict):
            u, v = d["bounce"]["u"] * scale, d["bounce"]["v"] * scale
            canvas.create_oval(u - 6, v - 6, u + 6, v + 6, outline="red", width=2)
        lines = [f"frame {f}  ({f / fps:.3f} s)", f"mode: {state['mode'] or '-'}", ""]
        for i, x in enumerate(doc["deliveries"]):
            mark = ">" if i == state["sel"] else " "
            b = x["bounce"] if not isinstance(x["bounce"], dict) else f"f{x['bounce']['frame']}"
            lines.append(f"{mark} {x['id']}: release {x['releaseFrame']}  bounce {b}")
        status.set("\n".join(lines))
        if d:
            for k, v in vars_.items():
                v.set(d.get(k, CANT))
            note.set(d.get("notes", ""))

    def step(n):
        state["frame"] = max(0, state["frame"] + n)
        refresh()

    def select(i):
        if not doc["deliveries"]:
            return
        state["sel"] = i % len(doc["deliveries"])
        r = current()["releaseFrame"]
        if isinstance(r, int):
            state["frame"] = r
        refresh()

    def add_delivery():
        doc["deliveries"].append(blank_delivery(state["frame"]))
        renumber(doc)
        state["sel"] = next(i for i, d in enumerate(doc["deliveries"]) if d["releaseFrame"] == state["frame"])
        persist(); refresh()

    def set_release():
        if current():
            current()["releaseFrame"] = state["frame"]
            renumber(doc); persist(); refresh()

    def set_bounce_mode():
        state["mode"] = "bounce: click the ball where it touches the pitch"
        refresh()

    def bounce_flag(value):
        if current():
            current()["bounce"] = value
            persist(); refresh()

    def click(ev):
        u, v = ev.x / scale, ev.y / scale
        if state["mode"] and current():
            current()["bounce"] = {"frame": state["frame"], "u": round(u, 1), "v": round(v, 1)}
            state["mode"] = None
            persist()
        show_zoom(u, v)
        refresh()

    def show_zoom(u, v):
        x0, y0 = int(max(0, min(W - 160, u - 80))), int(max(0, min(H - 160, v - 80)))
        t, im = decode(clip, state["frame"] / fps, 1, crop=(x0, y0, x0 + 160, y0 + 160))[0]
        z = im.resize((480, 480), resample=0)
        if state["zoom"] is None or not state["zoom"][0].winfo_exists():
            top = tk.Toplevel(root)
            top.title("Zoom (full resolution, 3x)")
            lbl = tk.Label(top)
            lbl.pack()
            state["zoom"] = (top, lbl)
        photo = ImageTk.PhotoImage(z)
        state["zoom"][1].configure(image=photo)
        state["zoom"][1].image = photo
        state["zoom"][0].title(f"Zoom at ({x0 + 80}, {y0 + 80}) frame {state['frame']}")

    def changed(field):
        if current():
            current()[field] = vars_[field].get()
            persist()

    row = 1
    for field, allowed in CHOICES.items():
        tk.Label(root, text=field).grid(row=row, column=1, sticky="w")
        tk.OptionMenu(root, vars_[field], *allowed, command=lambda _v, f=field: changed(f)).grid(row=row, column=2, sticky="we")
        row += 1
    tk.Label(root, text="notes").grid(row=row, column=1, sticky="w")
    entry = tk.Entry(root, textvariable=note, width=40)
    entry.grid(row=row, column=2)
    entry.bind("<Return>", lambda _e: (current().__setitem__("notes", note.get()), persist(), root.focus_set()))
    row += 1
    for text, fn in [("Add delivery here (a)", add_delivery), ("Release = this frame (r)", set_release),
                     ("Bounce: click it (b)", set_bounce_mode), ("Bounce not visible (v)", lambda: bounce_flag("NOT_VISIBLE")),
                     ("Bounce can't tell (c)", lambda: bounce_flag(CANT)),
                     ("Previous ball (p)", lambda: select((state["sel"] or 0) - 1)), ("Next ball (n)", lambda: select((state["sel"] or 0) + 1))]:
        tk.Button(root, text=text, command=fn).grid(row=row, column=1, columnspan=2, sticky="we")
        row += 1
    tk.Label(root, justify="left", text="Left/Right: 1 frame   Shift: 10   Up/Down: 1 s\nClick: zoom (full resolution)").grid(row=row, column=1, columnspan=2, sticky="w")

    canvas.bind("<Button-1>", click)
    for key, n in [("<Left>", -1), ("<Right>", 1), ("<Shift-Left>", -10), ("<Shift-Right>", 10), ("<Up>", round(fps)), ("<Down>", -round(fps))]:
        root.bind(key, lambda _e, n=n: step(n))
    for key, fn in [("a", add_delivery), ("r", set_release), ("b", set_bounce_mode), ("v", lambda: bounce_flag("NOT_VISIBLE")),
                    ("c", lambda: bounce_flag(CANT)), ("n", lambda: select((state["sel"] or 0) + 1)), ("p", lambda: select((state["sel"] or 0) - 1))]:
        root.bind(key, lambda e, fn=fn: None if e.widget is entry else fn())
    refresh()
    root.mainloop()


# ---------------------------------------------------------------- CLI

def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    p = sub.add_parser("init"); p.add_argument("clip")
    p.add_argument("--camera", required=True, choices=SETUP["cameraPosition"])
    p.add_argument("--hand", required=True, choices=SETUP["battingHand"])
    p.add_argument("--bowler", required=True, choices=SETUP["bowlerType"])
    p.add_argument("--by", default="founder")
    sub.add_parser("gui").add_argument("clip")
    p = sub.add_parser("sheet"); p.add_argument("clip")
    p.add_argument("--at", type=float, required=True); p.add_argument("--count", type=int, default=24)
    p.add_argument("--every", type=int, default=1); p.add_argument("--crop")
    p.add_argument("--cols", type=int, default=6); p.add_argument("--cell", type=int, default=240)
    p.add_argument("--diff", action="store_true", help="difference from the previous frame (moving ball stands out)")
    p.add_argument("--out", required=True)
    p = sub.add_parser("add"); p.add_argument("clip"); p.add_argument("--release", required=True)
    p = sub.add_parser("set"); p.add_argument("clip"); p.add_argument("delivery"); p.add_argument("field"); p.add_argument("value")
    p = sub.add_parser("bounce"); p.add_argument("clip"); p.add_argument("delivery"); p.add_argument("values", nargs="+")
    sub.add_parser("check").add_argument("clip")
    sub.add_parser("show").add_argument("clip")
    a = ap.parse_args(argv)
    clip = Path(a.clip).expanduser()
    path = labels_path(clip)

    if a.cmd == "init":
        if path.exists():
            raise SystemExit(f"{path} exists")
        save(path, new_file(probe(clip), a.camera, a.hand, a.bowler, a.by))
        print(f"wrote {path} (outside git: never commit it)")
    elif a.cmd == "gui":
        gui(clip)
    elif a.cmd == "sheet":
        fps = float(json.loads(path.read_text())["clip"]["fps"]) if path.exists() else probe(clip)["fps"]
        crop = tuple(int(x) for x in a.crop.split(",")) if a.crop else None
        contact_sheet(clip, a.at, a.count, a.every, crop, a.cols, a.cell, fps, Path(a.out), a.diff)
    elif a.cmd in ("add", "set", "bounce"):
        doc = load(path)
        if a.cmd == "add":
            doc["deliveries"].append(blank_delivery(a.release if a.release == CANT else int(a.release)))
            renumber(doc)
        elif a.cmd == "set":
            set_field(doc, a.delivery, a.field, a.value)
        else:
            d = next((x for x in doc["deliveries"] if x["id"] == a.delivery), None)
            if d is None:
                raise SystemExit(f"no delivery {a.delivery}")
            v = a.values
            d["bounce"] = v[0] if len(v) == 1 else {"frame": int(v[0]), "u": float(v[1]), "v": float(v[2])}
        problems = check(doc)
        if problems:
            raise SystemExit("\n".join(problems))
        save(path, doc)
    elif a.cmd == "check":
        problems = check(json.loads(path.read_text()))
        print("\n".join(problems) or "ok")
        return 1 if problems else 0
    elif a.cmd == "show":
        print(json.dumps(load(path), indent=1))
    return 0


if __name__ == "__main__":
    sys.exit(main())
