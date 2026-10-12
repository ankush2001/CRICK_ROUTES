# ADR 0002: Camera Link (external action cameras)

> **Current context — 2026-10-12:** Camera Link source history is integrated into main; the old long-lived branch has been removed. This dated ADR retains camera-support/design rationale. Current Expo import/export implementation and outstanding hardware acceptance are recorded in [parity](../migration/parity.md).

- **Status:** Proposed (2026-10-06). Waiting for founder decisions F1–F10 in [CAMERA_LINK.md](../CAMERA_LINK.md) §18
- **Deciders:** founder; owners' board (Aria, Dev, Maya)
- **Authors:** Camera Lab (Rohan, with Tara and Vikram)
- **Branch:** work lives on the long-lived `camera-link` branch until it's ready for `main`

## Context

The founder wants action cameras to record while Crick Routes analyses the footage, for better
optics, a wider view, stabilisation, and to keep the phone out of the heat. It should feel as
seamless as AirPods pairing and be a paid feature. The founder owns a **DJI Osmo Nano** and no
GoPro. Research is in [CAMERA_LINK.md](../CAMERA_LINK.md).

Key facts:
1. DJI has **no public SDK for Osmo cameras**. Its open Bluetooth remote protocol covers the Osmo
   Action 4, 5 Pro and 6 and the Osmo 360, **not the Nano**. DJI's accessory list marks the Nano
   as incompatible with that remote. Nano footage reaches a phone only by **USB-C via the
   Vision Dock**, **microSD export**, or **DJI Mimo** downloads.
2. The Nano's 240 fps is **1080p slow motion only**, and is probably written as a 30 fps file
   (8× slower). Its lens is **143°**. Our calibration assumes an undistorted pinhole camera.
3. **GoPro's Open GoPro API** (BLE + HTTP over Wi-Fi or USB) gives control, preview and download
   on HERO9–13 and MAX 2, but we have no GoPro to test with.
4. A truly unprompted AirPods-style pop-up is Apple-only. **AccessorySetupKit** (iOS 18+) gives
   a system pairing sheet inside our app for Bluetooth or Wi-Fi accessories, including a second
   iPhone running our app.
5. Selling it needs in-app purchase, which needs the **paid Apple Developer Program**. So does
   the Hotspot capability for joining a camera's Wi-Fi.

## Decision (proposed)

1. **One `CameraSource` abstraction** for the phone, imported files, the Osmo Nano, a second
   iPhone and GoPro. Every source produces a `CapturedClip` with its **capture rate** (file fps ×
   slow-motion factor), **camera model** and **lens mode**. The analysis flow doesn't change.
   Pure models go in a new Foundation-only `CRCamera` target in CRCore; Apple-framework sources
   go in the app. The contract gets an additive 1.3 with the capture fields.
2. **Phase 1 = Osmo Nano, import-first**: Files/USB-C and Photos import, recognising camera
   files, the slow-motion capture-rate fix, lens correction (camera Dewarp mode or a per-model
   profile applied to points, not frames), auto-cut with "keep only the deliveries", and an
   import card when new camera clips are found. **No reverse-engineering** of DJI's private
   Wi-Fi protocol.
3. **Phase 2 = second iPhone as a remote camera** with an AccessorySetupKit pairing sheet, live
   preview and remote record. Then two-camera sessions.
4. **Phase 3 = GoPro** through Open GoPro, once we have a camera, GoPro's terms are checked and
   the paid account exists. **Phase 4 = Osmo Action and Osmo 360** remote start/stop via DJI's protocol.
5. **Pricing rule:** Camera Link sits inside **one Crick Routes Pro plan**. Pay for convenience
   and new capabilities, **never for accuracy or your own data**. Importing any video by hand,
   the frame-rate fix, lens correction and all results stay free.

## Consequences

- Phase 1 works with the founder's camera now and needs no purchase (apart from the paid Apple
  account before charging money).
- The Nano never gets remote control or live preview unless DJI opens it up. We say so plainly.
- Lens profiles and capture-rate handling improve **all** imported footage, not only Camera Link.
- iOS-first. Android follows on its own branch later ([ADR 0001](0001-platform-strategy.md)).
- New risks: Photos-access privacy, heat claims, file sizes, brand-name use. See CAMERA_LINK.md §17.

## Alternatives rejected

- **Reverse-engineer DJI Mimo's Wi-Fi protocol** for Nano preview and download: undocumented,
  fragile, and against the spirit of DJI's terms.
- **Wait for a GoPro** before doing anything: it delays everything for a camera we don't own.
- **A separate Camera Link add-on**: stacked payments are a top complaint in the category (MARKET.md C2).
- **Paywalling lens correction:** it makes numbers right, so free-tier results would be wrong by design.
