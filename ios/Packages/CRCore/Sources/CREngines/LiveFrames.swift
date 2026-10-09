import Foundation

// Live mode (docs/LIVE_SPEED.md §2): the camera hands over 4:2:0 YUV buffers in the sensor's
// (stored) orientation. On the capture queue only bytes are copied (`LiveYUVCrop`); the analysis
// queue turns them into the upright max(R, G, B) / spread frames the detector already uses, so
// the live pass runs the post-analysis code on the same kind of frames. Pure: tested with arrays.

/// How a stored camera buffer turns upright: the four rotations a video track's preferred
/// transform can have (`AVBallFrameSource.Orientation`), named by the clockwise rotation.
public enum UprightOrientation: Int, Sendable, Codable, CaseIterable, Equatable {
    /// Stored = upright (back camera: landscape, the phone's top to the left).
    case up = 0
    /// Rotated 90° clockwise: portrait (the usual iPhone video).
    case right = 90
    case down = 180
    /// Rotated 270° clockwise: portrait, upside down.
    case left = 270

    public var swapsAxes: Bool { self == .right || self == .left }

    /// The nearest of the four, from a rotation angle in degrees (AVFoundation's `videoRotationAngle`).
    public init(rotationDegrees: Double) {
        let r = ((Int((rotationDegrees / 90).rounded()) % 4) + 4) % 4
        self = UprightOrientation(rawValue: r * 90) ?? .right
    }

    /// The orientation a video recorded now would be upright in, from Core Motion's gravity
    /// (device frame: x right, y up, z out of the screen): portrait when the phone stands up,
    /// landscape when it lies on its side. Pure, so the recording, the crops and the gravity prior
    /// all agree by construction.
    public init(gravityX x: Double, y: Double) {
        if abs(y) >= abs(x) {
            self = y <= 0 ? .right : .left
        } else {
            self = x <= 0 ? .up : .down
        }
    }

    /// Stored pixel for an upright pixel (`w` × `h` = the stored buffer's size), as
    /// `AVBallFrameSource.Orientation.stored`.
    @inline(__always) public func stored(_ x: Int, _ y: Int, w: Int, h: Int) -> (Int, Int) {
        switch self {
        case .up: (x, y)
        case .right: (y, h - 1 - x)
        case .left: (w - 1 - y, x)
        case .down: (w - 1 - x, h - 1 - y)
        }
    }

    /// Upright size of a stored buffer.
    public func uprightSize(storedWidth w: Int, storedHeight h: Int) -> (width: Int, height: Int) {
        swapsAxes ? (h, w) : (w, h)
    }

    /// The stored-buffer rectangle that holds an upright rectangle, widened to even coordinates
    /// (4:2:0 chroma covers 2 × 2 pixels).
    public func storedRect(of r: PixelRect, storedWidth w: Int, storedHeight h: Int) -> PixelRect {
        let a = stored(r.x0, r.y0, w: w, h: h), b = stored(r.x1 - 1, r.y1 - 1, w: w, h: h)
        let x0 = min(a.0, b.0) & ~1, y0 = min(a.1, b.1) & ~1
        let x1 = min(w, (max(a.0, b.0) + 2) & ~1), y1 = min(h, (max(a.1, b.1) + 2) & ~1)
        return PixelRect(x0: max(0, x0), y0: max(0, y0), x1: x1, y1: y1)
    }

    /// Gravity (Core Motion, device frame: x right, y up, z out of the screen) in the camera axes of
    /// the upright picture (x right, y down, z forward), the frame `PitchCalibration.fit` takes it in.
    /// The back camera looks along −z.
    public func cameraGravity(deviceX gx: Double, y gy: Double, z gz: Double) -> [Double] {
        let v: (Double, Double, Double)
        switch self {
        case .right: v = (gx, -gy, -gz)
        case .left: v = (-gx, gy, -gz)
        case .up: v = (-gy, -gx, -gz)
        case .down: v = (gy, gx, -gz)
        }
        let n = (v.0 * v.0 + v.1 * v.1 + v.2 * v.2).squareRoot()
        guard n > 0 else { return [0, 1, 0] }
        return [v.0 / n, v.1 / n, v.2 / n]
    }
}

/// A byte copy of the flight region from one 4:2:0 bi-planar camera buffer (Y plane, then
/// interleaved Cb Cr at half size), in the stored orientation. Cheap to make on the capture queue;
/// converted to an upright `BallFrame` later.
public struct LiveYUVCrop: Sendable {
    /// Seconds into the recording.
    public var time: Double
    public var orientation: UprightOrientation
    public var storedWidth: Int
    public var storedHeight: Int
    /// The upright region asked for (the calibration's flight region, clipped to the frame).
    public var region: PixelRect
    /// Where the copy came from in the stored buffer (even-aligned).
    public var rect: PixelRect
    public var luma: [UInt8]
    /// (rect.width / 2) × (rect.height / 2) pairs of Cb, Cr.
    public var chroma: [UInt8]

    public var byteCount: Int { luma.count + chroma.count }

    /// Copies `region` (upright) out of the planes.
    public init(time: Double, orientation: UprightOrientation, storedWidth: Int, storedHeight: Int, region: PixelRect,
                luma: UnsafePointer<UInt8>, lumaBytesPerRow: Int, chroma: UnsafePointer<UInt8>, chromaBytesPerRow: Int) {
        let up = orientation.uprightSize(storedWidth: storedWidth, storedHeight: storedHeight)
        let reg = PixelRect(x0: max(0, region.x0), y0: max(0, region.y0), x1: min(up.width, region.x1), y1: min(up.height, region.y1))
        let r = orientation.storedRect(of: reg, storedWidth: storedWidth, storedHeight: storedHeight)
        self.time = time
        self.orientation = orientation
        self.storedWidth = storedWidth
        self.storedHeight = storedHeight
        self.region = reg
        self.rect = r
        let w = max(0, r.width), h = max(0, r.height)
        var y = [UInt8](repeating: 0, count: w * h)
        var c = [UInt8](repeating: 0, count: (w / 2) * (h / 2) * 2)
        y.withUnsafeMutableBufferPointer { dst in
            for row in 0..<h {
                (dst.baseAddress! + row * w).update(from: luma + (r.y0 + row) * lumaBytesPerRow + r.x0, count: w)
            }
        }
        c.withUnsafeMutableBufferPointer { dst in
            let cw = (w / 2) * 2
            for row in 0..<(h / 2) {
                (dst.baseAddress! + row * cw).update(from: chroma + (r.y0 / 2 + row) * chromaBytesPerRow + r.x0, count: cw)
            }
        }
        self.luma = y
        self.chroma = c
    }

    /// The upright frame the detector reads: per pixel max(R, G, B) and max − min, from BT.709
    /// full-range YCbCr (what the camera's 420f buffers carry), each channel clamped to 0…255.
    @_optimize(speed) public func ballFrame() -> BallFrame {
        let reg = region
        let n = reg.width * reg.height
        var value = [UInt8](repeating: 0, count: n), spread = [UInt8](repeating: 0, count: n)
        let rw = rect.width, cw = (rect.width / 2) * 2
        let sw = storedWidth, sh = storedHeight, o = orientation
        let x0 = rect.x0, y0 = rect.y0
        luma.withUnsafeBufferPointer { yb in
            chroma.withUnsafeBufferPointer { cb in
                value.withUnsafeMutableBufferPointer { vb in
                    spread.withUnsafeMutableBufferPointer { sb in
                        var i = 0
                        for y in reg.y0..<reg.y1 {
                            for x in reg.x0..<reg.x1 {
                                let (xs, ys) = o.stored(x, y, w: sw, h: sh)
                                let lx = xs - x0, ly = ys - y0
                                let yy = Int(yb[ly * rw + lx])
                                let ci = (ly / 2) * cw + (lx / 2) * 2
                                let u = Int(cb[ci]) - 128, v = Int(cb[ci + 1]) - 128
                                // BT.709: R = Y + 1.5748 Cr, G = Y − 0.1873 Cb − 0.4681 Cr, B = Y + 1.8556 Cb (×1024).
                                let r = clamp255(yy + (1613 * v) >> 10)
                                let g = clamp255(yy - (192 * u + 479 * v) >> 10)
                                let b = clamp255(yy + (1900 * u) >> 10)
                                let hi = max(r, max(g, b)), lo = min(r, min(g, b))
                                vb[i] = UInt8(hi)
                                sb[i] = UInt8(hi - lo)
                                i += 1
                            }
                        }
                    }
                }
            }
        }
        return BallFrame(time: time, region: reg, value: value, spread: spread)
    }
}

@inline(__always) private func clamp255(_ v: Int) -> Int { v < 0 ? 0 : (v > 255 ? 255 : v) }

extension ScanFrame {
    /// The delivery scan's small grey frame from a camera buffer's Y plane: `width` pixels wide,
    /// upright, each pixel the mean of the block of camera pixels it covers (as
    /// `AVBallFrameSource.scanFrames` when the decoder doesn't scale).
    @_optimize(speed) public static func fromLuma(time: Double, orientation: UprightOrientation, storedWidth bw: Int, storedHeight bh: Int,
                                                  luma: UnsafePointer<UInt8>, bytesPerRow: Int, width outW: Int) -> ScanFrame {
        let up = orientation.uprightSize(storedWidth: bw, storedHeight: bh)
        let outH = Int((Double(up.height) * Double(outW) / Double(up.width) / 2).rounded()) * 2
        let sw = orientation.swapsAxes ? outH : outW, sh = orientation.swapsAxes ? outW : outH
        let fx = max(1, bw / sw), fy = max(1, bh / sh)
        var out = [UInt8](repeating: 0, count: outW * outH)
        out.withUnsafeMutableBufferPointer { o in
            for y in 0..<outH {
                for x in 0..<outW {
                    let (xs, ys) = orientation.stored(x, y, w: sw, h: sh)
                    let bx0 = min(bw - fx, xs * bw / sw), by0 = min(bh - fy, ys * bh / sh)
                    var sum = 0
                    for by in by0..<(by0 + fy) {
                        let row = luma + by * bytesPerRow
                        for bx in bx0..<(bx0 + fx) { sum += Int(row[bx]) }
                    }
                    o[y * outW + x] = UInt8(sum / (fx * fy))
                }
            }
        }
        return ScanFrame(time: time, width: outW, height: outH, luma: out)
    }
}

// MARK: - Parallel work

/// `work(0..<n)` on several cores, results in order (sequential when `parallel` is false).
func parallelMap<T>(_ n: Int, parallel: Bool = true, _ work: @Sendable (Int) -> T) -> [T] {
    guard n > 0 else { return [] }
    guard parallel, n > 1 else { return (0..<n).map(work) }
    let slots = UnsafeMutableBufferPointer<T?>.allocate(capacity: n)
    slots.initialize(repeating: nil)
    defer { slots.deinitialize(); slots.deallocate() }
    let box = Slots(buffer: slots)
    // Each iteration writes its own slot only.
    DispatchQueue.concurrentPerform(iterations: n) { i in box.buffer[i] = work(i) }
    return slots.map { $0! }
}

private struct Slots<T>: @unchecked Sendable {
    let buffer: UnsafeMutableBufferPointer<T?>
}

// MARK: - Bounded buffers

/// A ring of at most `capacity` elements: appending to a full ring drops the oldest. Live mode
/// keeps its recent converted frames here, so memory can't grow with the session.
public struct BoundedRing<Element> {
    public let capacity: Int
    private var storage: [Element?]
    private var head = 0
    public private(set) var count = 0
    /// Elements pushed out by newer ones.
    public private(set) var dropped = 0

    public init(capacity: Int) {
        precondition(capacity > 0)
        self.capacity = capacity
        storage = Array(repeating: nil, count: capacity)
    }

    public var isEmpty: Bool { count == 0 }

    public mutating func append(_ e: Element) {
        let i = (head + count) % capacity
        if count == capacity {
            storage[head] = e
            head = (head + 1) % capacity
            dropped += 1
        } else {
            storage[i] = e
            count += 1
        }
    }

    /// 0 = the oldest kept.
    public subscript(i: Int) -> Element {
        precondition(i >= 0 && i < count)
        return storage[(head + i) % capacity]!
    }

    public var last: Element? { count > 0 ? self[count - 1] : nil }

    /// Oldest first.
    public var elements: [Element] { (0..<count).map { self[$0] } }

    public mutating func removeAll() {
        storage = Array(repeating: nil, count: capacity)
        head = 0
        count = 0
    }
}

/// A first-in, first-out queue that refuses new elements past `capacity` (the caller decides what
/// to drop): live mode's pending camera copies, so an analysis that falls behind can't eat memory.
public struct BoundedQueue<Element> {
    public let capacity: Int
    private var items: [Element] = []
    private var start = 0
    /// Elements refused because the queue was full.
    public private(set) var refused = 0

    public init(capacity: Int) {
        precondition(capacity > 0)
        self.capacity = capacity
    }

    public var count: Int { items.count - start }
    public var isEmpty: Bool { count == 0 }
    public var isFull: Bool { count >= capacity }

    /// Adds `e`, or returns false (and counts it) when full.
    @discardableResult
    public mutating func push(_ e: Element) -> Bool {
        guard !isFull else { refused += 1; return false }
        items.append(e)
        return true
    }

    /// Up to `max` elements, oldest first.
    public mutating func pop(max: Int = .max) -> [Element] {
        let n = min(max, count)
        let out = Array(items[start..<(start + n)])
        start += n
        if start > 64 && start * 2 > items.count { items.removeFirst(start); start = 0 }
        return out
    }

    public mutating func removeAll() { items.removeAll(); start = 0 }

    /// Removes the elements `drop` picks, keeping the order of the rest.
    public mutating func removeAll(where drop: (Element) -> Bool) {
        items = Array(items[start...]).filter { !drop($0) }
        start = 0
    }
}
