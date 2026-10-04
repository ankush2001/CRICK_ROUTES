import SwiftUI
import CRContract
import CREngines
import CRDesign

/// Tap-to-calibrate (docs/HOW_TO_RECORD.md §7, docs/DESIGN.md "Calibration"). Runs after a Pitch
/// map video is recorded or picked, before analysis: a still from the video, six taps in the
/// engine's order with a magnifier, a live pitch outline, and the engine's own check. Never a dead
/// end: "Skip calibration" is always there, and analysis then says length is not measurable.
struct CalibrationScreen: View {
    @Bindable var model: CalibrationModel
    /// Called with the result, or nil when the user backs out without choosing.
    let onFinish: (CalibrationOutcome?) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var scrubTime: Double = 0

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                VStack(spacing: 0) {
                    CalibrationFrameView(model: model)
                        .frame(height: geo.size.height * (typeSize.isAccessibilitySize ? 0.42 : 0.58))
                        .background(Color.black)
                    ScrollView {
                        panel.padding(CRSpacing.m)
                    }
                    .background(CRColor.background)
                }
            }
            .navigationTitle(CalibrationCopy.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back") { onFinish(nil) }
                }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button { model.undo() } label: { Label("Undo", systemImage: "arrow.uturn.backward") }
                        .disabled(model.taps.points.isEmpty)
                        .accessibilityIdentifier("calibration.undo")
                    Button { model.reset() } label: { Label("Start again", systemImage: "arrow.counterclockwise") }
                        .disabled(model.taps.points.isEmpty)
                        .accessibilityIdentifier("calibration.reset")
                }
            }
            .sensoryFeedback(.selection, trigger: model.taps.points.count)
            .task {
                scrubTime = model.frameTime
                if model.frame == nil { await model.loadFrame() }
            }
        }
    }

    // MARK: Panel

    private var panel: some View {
        VStack(alignment: .leading, spacing: CRSpacing.m) {
            HStack(alignment: .top, spacing: CRSpacing.s) {
                VStack(alignment: .leading, spacing: CRSpacing.xxs) {
                    Text(CalibrationCopy.progress(model.taps))
                        .font(CRFont.micro).textCase(.uppercase).tracking(0.4)
                        .foregroundStyle(CRColor.textSecondary)
                        .accessibilityIdentifier("calibration.progress")
                    Text(model.next.map(CalibrationCopy.instruction) ?? CalibrationCopy.checkOutline)
                        .font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if !typeSize.isAccessibilitySize {
                    TapOrderDiagram(current: model.next, done: model.taps.points.count)
                        .frame(width: 56, height: 80)
                        .accessibilityHidden(true)
                }
            }
            if model.isComplete { verdictCard }
            if model.selected != nil, !model.taps.points.isEmpty { NudgePad(model: model) }
            frameScrubber
            actions
            DisclosureGroup("Can't see the stumps?") {
                Text(CalibrationCopy.needsSight)
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, CRSpacing.xs)
            }
            .font(CRFont.callout).tint(CRColor.accent)
            Text(CalibrationCopy.dontMove)
                .font(CRFont.caption).foregroundStyle(CRColor.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var verdictCard: some View {
        if let check = model.check, let verdict = CalibrationCopy.verdict(check) {
            let ok = check.isUsable
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                Label(verdict, systemImage: ok ? (check.looseTaps.isEmpty ? "checkmark.circle.fill" : "exclamationmark.circle")
                                              : "exclamationmark.triangle.fill")
                    .font(CRFont.callout)
                    .foregroundStyle(ok && check.looseTaps.isEmpty ? CRColor.textPrimary : CRColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("calibration.verdict")
                switch check.problem {
                case .creaseEndsSwapped(let far):
                    Button("Swap points \(far ? "5 and 6" : "2 and 3")") { model.swapCreaseEnds(farEnd: far) }
                        .buttonStyle(CRSecondaryButtonStyle())
                case .endsSwapped, .poorFit:
                    Button("Start again") { model.reset() }.buttonStyle(CRSecondaryButtonStyle())
                default:
                    EmptyView()
                }
            }
            .crCard(padding: CRSpacing.s)
        }
    }

    @ViewBuilder
    private var frameScrubber: some View {
        if model.duration > 0.2 {
            VStack(alignment: .leading, spacing: CRSpacing.xxs) {
                Text("Frame at \(Self.time(scrubTime)) · \(CalibrationCopy.frameHint)")
                    .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Slider(value: $scrubTime, in: 0...model.duration) { editing in
                    if !editing { Task { await model.showFrame(at: scrubTime) } }
                }
                .tint(CRColor.accent)
                .accessibilityLabel("Frame from the video")
                .accessibilityValue(Self.time(scrubTime))
            }
        }
    }

    private var actions: some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Button {
                if let outcome = model.outcome { onFinish(outcome) }
            } label: {
                Label(CalibrationCopy.use, systemImage: "sparkles")
            }
            .buttonStyle(CRPrimaryButtonStyle())
            .disabled(!model.isUsable)
            .accessibilityIdentifier("calibration.use")
            if model.failedChecks >= 2 {
                Text(CalibrationCopy.failedTwice)
                    .font(CRFont.callout).foregroundStyle(CRColor.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(CalibrationCopy.skip) { onFinish(.skipped) }
                .buttonStyle(CRSecondaryButtonStyle())
                .accessibilityIdentifier("calibration.skip")
                .accessibilityHint(CalibrationCopy.skipDetail)
            Text(CalibrationCopy.skipDetail)
                .font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityHidden(true)
        }
    }

    static func time(_ s: Double) -> String {
        let t = max(0, s)
        return String(format: "%d:%04.1f", Int(t) / 60, t.truncatingRemainder(dividingBy: 60))
    }
}

// MARK: - The frame, the overlay and the magnifier

private struct CalibrationFrameView: View {
    let model: CalibrationModel

    @State private var drag: DragState?

    private struct DragState {
        var location: CGPoint
        /// Moving a tap already placed (with where it started), or placing the next one.
        var moving: PitchTapTarget?
        var origin: ImagePoint?
        var pending: ImagePoint?
    }

    var body: some View {
        GeometryReader { geo in
            let rect = fittedRect(in: geo.size)
            ZStack(alignment: .topLeading) {
                if let image = model.frame {
                    Image(uiImage: image).resizable()
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                } else {
                    VStack(spacing: CRSpacing.xs) {
                        if model.frameError {
                            Image(systemName: "photo.badge.exclamationmark").font(.title)
                            Text("Couldn't read a frame here. Try another moment, or skip calibration.")
                                .multilineTextAlignment(.center)
                        } else {
                            ProgressView()
                        }
                    }
                    .font(CRFont.callout).foregroundStyle(.white)
                    .frame(width: geo.size.width, height: geo.size.height)
                }
                Canvas { ctx, _ in drawOverlay(ctx, rect) }
                    .allowsHitTesting(false)
                if let drag, let image = model.frame {
                    Loupe(image: image, rect: rect, at: drag.location)
                        .position(loupeCentre(drag.location, in: geo.size))
                        .allowsHitTesting(false)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0).onChanged { changed($0, rect) }.onEnded { ended($0, rect) })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(CalibrationCopy.frameAccessibility)
            .accessibilityValue("\(model.taps.points.count) of 6 points tapped")
            .accessibilityIdentifier("calibration.frame")
        }
    }

    private func fittedRect(in size: CGSize) -> CGRect {
        let aspect = model.frame.map { $0.size.width / max($0.size.height, 1) } ?? CGFloat(model.width) / CGFloat(model.height)
        var w = size.width, h = w / aspect
        if h > size.height { h = size.height; w = h * aspect }
        return CGRect(x: (size.width - w) / 2, y: (size.height - h) / 2, width: w, height: h)
    }

    private func normalised(_ p: CGPoint, _ rect: CGRect) -> ImagePoint {
        ImagePoint(Double((p.x - rect.minX) / rect.width), Double((p.y - rect.minY) / rect.height))
    }

    private func view(_ p: ImagePoint, _ rect: CGRect) -> CGPoint {
        CGPoint(x: rect.minX + CGFloat(p.u) * rect.width, y: rect.minY + CGFloat(p.v) * rect.height)
    }

    /// Above the finger so it isn't hidden by it; below when there's no room above.
    private func loupeCentre(_ p: CGPoint, in size: CGSize) -> CGPoint {
        let r = Loupe.size / 2 + 8
        let y = p.y - Loupe.size * 0.9 >= r ? p.y - Loupe.size * 0.9 : p.y + Loupe.size * 0.9
        return CGPoint(x: min(max(p.x, r), size.width - r), y: min(max(y, r), size.height - r))
    }

    // MARK: Gesture

    private func changed(_ value: DragGesture.Value, _ rect: CGRect) {
        guard model.frame != nil else { return }
        if drag == nil {
            // Until all six are in, a touch always places the next point (the far end's points sit
            // close together, so "near an old point" can't mean "move it"); afterwards it drags the
            // nearest one. Undo, or the nudge buttons, fix a point before then.
            let start = normalised(value.startLocation, rect)
            let radius = Double(36 / max(rect.width, 1))
            if model.next != nil {
                drag = DragState(location: value.location)
            } else if let t = model.tapNear(start, radius: radius, aspect: Double(rect.height / max(rect.width, 1))) {
                drag = DragState(location: value.location, moving: t, origin: model.taps.point(t))
                model.selected = t
            } else {
                return
            }
        }
        drag?.location = value.location
        if let t = drag?.moving, let o = drag?.origin {
            model.move(t, to: ImagePoint(o.u + Double(value.translation.width / rect.width),
                                         o.v + Double(value.translation.height / rect.height)))
        } else {
            drag?.pending = normalised(value.location, rect)
        }
    }

    private func ended(_ value: DragGesture.Value, _ rect: CGRect) {
        defer { drag = nil }
        guard let d = drag else { return }
        if d.moving != nil {
            model.finishMove()
        } else if let p = d.pending {
            model.tap(at: p)
        }
    }

    // MARK: Drawing

    private func drawOverlay(_ ctx: GraphicsContext, _ rect: CGRect) {
        let usable = model.check?.isUsable == true
        let lineColor = usable ? CRColor.Contact.middled : Color.white
        for seg in model.overlay.segments {
            var path = Path()
            path.move(to: view(seg.from, rect)); path.addLine(to: view(seg.to, rect))
            let style = seg.kind == .edge ? StrokeStyle(lineWidth: 1, dash: [5, 4]) : StrokeStyle(lineWidth: 1.5)
            ctx.stroke(path, with: .color(Color.black.opacity(0.6)), style: StrokeStyle(lineWidth: style.lineWidth + 1.5, dash: style.dash))
            ctx.stroke(path, with: .color(lineColor.opacity(0.9)), style: style)
        }
        // Where the next points should land, once four taps fix the ground.
        for (target, p) in model.overlay.expected where target == model.next {
            let c = view(p, rect)
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 14, y: c.y - 14, width: 28, height: 28)),
                       with: .color(CRColor.accent.opacity(0.8)), style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
        }
        let suspects: [PitchTapTarget] = {
            if case .suspectTaps(let t) = model.check?.problem { return t }
            return model.check?.looseTaps ?? []
        }()
        for target in PitchTapTarget.allCases {
            guard let p = model.taps.point(target) else { continue }
            marker(ctx, at: view(p, rect), number: target.number, selected: target == model.selected,
                   suspect: suspects.contains(target))
        }
        if let pending = drag?.pending, let next = model.next {
            marker(ctx, at: view(pending, rect), number: next.number, selected: true, suspect: false)
        }
    }

    private func marker(_ ctx: GraphicsContext, at c: CGPoint, number: Int, selected: Bool, suspect: Bool) {
        let tint = suspect ? CRColor.warning : (selected ? CRColor.accent : Color.white)
        // A crosshair with a gap at the centre, so the spot itself stays visible.
        for (dx, dy) in [(1.0, 0.0), (-1.0, 0.0), (0.0, 1.0), (0.0, -1.0)] {
            var p = Path()
            p.move(to: CGPoint(x: c.x + 3 * dx, y: c.y + 3 * dy))
            p.addLine(to: CGPoint(x: c.x + 10 * dx, y: c.y + 10 * dy))
            ctx.stroke(p, with: .color(.black.opacity(0.7)), lineWidth: 3.5)
            ctx.stroke(p, with: .color(tint), lineWidth: 1.8)
        }
        let label = Text("\(number)").font(.system(size: 11, weight: .bold)).foregroundStyle(Color.black)
        let badge = CGRect(x: c.x + 7, y: c.y - 21, width: 16, height: 16)
        ctx.fill(Path(ellipseIn: badge), with: .color(tint))
        ctx.draw(label, at: CGPoint(x: badge.midX, y: badge.midY))
    }
}

/// The magnifier: four times the frame around the finger, with a crosshair on the exact spot.
private struct Loupe: View {
    static let size: CGFloat = 124
    static let zoom: CGFloat = 4
    let image: UIImage
    let rect: CGRect
    let at: CGPoint

    var body: some View {
        let s = Self.size, z = Self.zoom
        ZStack {
            Image(uiImage: image).resizable()
                .frame(width: rect.width * z, height: rect.height * z)
                .offset(x: s / 2 - (at.x - rect.minX) * z, y: s / 2 - (at.y - rect.minY) * z)
                .frame(width: s, height: s, alignment: .topLeading)
            Path { p in
                p.move(to: CGPoint(x: s / 2 - 14, y: s / 2)); p.addLine(to: CGPoint(x: s / 2 - 3, y: s / 2))
                p.move(to: CGPoint(x: s / 2 + 3, y: s / 2)); p.addLine(to: CGPoint(x: s / 2 + 14, y: s / 2))
                p.move(to: CGPoint(x: s / 2, y: s / 2 - 14)); p.addLine(to: CGPoint(x: s / 2, y: s / 2 - 3))
                p.move(to: CGPoint(x: s / 2, y: s / 2 + 3)); p.addLine(to: CGPoint(x: s / 2, y: s / 2 + 14))
            }
            .stroke(CRColor.accent, lineWidth: 1.5)
        }
        .frame(width: s, height: s)
        .background(Color.black)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white, lineWidth: 2))
        .shadow(color: .black.opacity(0.5), radius: 6)
    }
}

/// Fine-tunes the selected point a pixel at a time: precision for everyone, and a way to adjust
/// a point without dragging (Switch Control, Voice Control).
private struct NudgePad: View {
    let model: CalibrationModel

    var body: some View {
        if let t = model.selected {
            VStack(alignment: .leading, spacing: CRSpacing.xs) {
                CRAdaptiveStack(spacing: CRSpacing.s) {
                    Text("Fine-tune point \(t.number)")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    HStack(spacing: CRSpacing.xs) {
                        nudge("arrow.left", "left", dx: -1, dy: 0, t)
                        nudge("arrow.up", "up", dx: 0, dy: -1, t)
                        nudge("arrow.down", "down", dx: 0, dy: 1, t)
                        nudge("arrow.right", "right", dx: 1, dy: 0, t)
                    }
                }
                // Choosing a point by number: the far end's points are too close to pick by touch.
                if model.taps.points.count > 1 {
                    CRFitRow(spacing: CRSpacing.xs) {
                        ForEach(Array(PitchTapTarget.allCases.prefix(model.taps.points.count)), id: \.self) { p in
                            Button("\(p.number)") { model.selected = p }
                                .font(CRFont.callout.weight(.semibold).monospacedDigit())
                                .frame(minWidth: 44, minHeight: 44)
                                .background(p == t ? CRColor.accent.opacity(0.2) : CRColor.surface,
                                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .foregroundStyle(p == t ? CRColor.accent : CRColor.textPrimary)
                                .accessibilityLabel("Point \(p.number), \(CalibrationCopy.name(p))")
                                .accessibilityAddTraits(p == t ? .isSelected : [])
                        }
                    }
                }
            }
        }
    }

    private func nudge(_ symbol: String, _ word: String, dx: Double, dy: Double, _ t: PitchTapTarget) -> some View {
        Button { model.nudge(dx: dx, dy: dy) } label: {
            Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
                .frame(width: 44, height: 44)
                .background(CRColor.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(CRColor.textPrimary)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel("Move point \(t.number) \(word)")
    }
}

/// Which point comes next, on a little drawing of the pitch seen from behind the bowler.
private struct TapOrderDiagram: View {
    let current: PitchTapTarget?
    let done: Int

    static let spots: [PitchTapTarget: CGPoint] = [
        .nearStumps: CGPoint(x: 0.5, y: 0.93), .nearCreaseLeft: CGPoint(x: 0.12, y: 0.8), .nearCreaseRight: CGPoint(x: 0.88, y: 0.8),
        .farStumps: CGPoint(x: 0.5, y: 0.08), .farCreaseLeft: CGPoint(x: 0.36, y: 0.16), .farCreaseRight: CGPoint(x: 0.64, y: 0.16),
    ]

    var body: some View {
        Canvas { ctx, size in
            func p(_ u: CGFloat, _ v: CGFloat) -> CGPoint { CGPoint(x: u * size.width, y: v * size.height) }
            var pitch = Path()
            pitch.move(to: p(0.3, 0.02)); pitch.addLine(to: p(0.7, 0.02)); pitch.addLine(to: p(1, 0.98)); pitch.addLine(to: p(0, 0.98))
            pitch.closeSubpath()
            ctx.fill(pitch, with: .color(CRColor.pitch))
            for (a, b) in [(PitchTapTarget.nearCreaseLeft, PitchTapTarget.nearCreaseRight), (.farCreaseLeft, .farCreaseRight)] {
                var l = Path()
                l.move(to: p(Self.spots[a]!.x, Self.spots[a]!.y)); l.addLine(to: p(Self.spots[b]!.x, Self.spots[b]!.y))
                ctx.stroke(l, with: .color(CRColor.chalk), lineWidth: 1)
            }
            for t in PitchTapTarget.allCases {
                let c = p(Self.spots[t]!.x, Self.spots[t]!.y)
                let isCurrent = t == current
                let r: CGFloat = isCurrent ? 5 : 3
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)),
                         with: .color(isCurrent ? CRColor.accent : (t.rawValue < done ? CRColor.textPrimary : CRColor.textTertiary)))
            }
        }
    }
}
