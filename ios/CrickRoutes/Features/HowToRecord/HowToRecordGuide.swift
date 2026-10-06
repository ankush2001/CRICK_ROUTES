import SwiftUI
import CRDesign

/// The "How to record" guide (docs/HOW_TO_RECORD.md §1–8), reachable from the new-analysis flow
/// and from Me › Settings › Help. Plain English, one idea per line. The pitch map's length and
/// speed are beta (they need the tap calibration and aren't validated yet); line is labelled as
/// coming, and nothing promises accuracy.
struct HowToRecordGuide: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: CRSpacing.l) {
                VStack(alignment: .leading, spacing: CRSpacing.xs) {
                    Text("Film it right once and every ball counts.")
                        .font(CRFont.title2).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Pitch map (length) and speed are in beta: they need a quick calibration, and their accuracy isn't checked yet. Line is still being built. Setting up this way now means your clips are ready for it.")
                        .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                section("1. Choose what you want to measure") {
                    bullet("Where your balls pitch (line and length): film from behind the bowler.")
                    bullet("How fast the ball is (beta): film from behind the bowler, as for the pitch map, at 240 fps. Side-on speed is coming.")
                    bullet("Your batting (footwork, head, balance): film side-on.")
                    note("One phone films one view. If you can only do one, choose what matters most today.")
                }

                section("2. Behind the bowler") {
                    SetupDiagram(setup: .behindBowler)
                    steps(CameraSetup.behindBowler.steps)
                    note("Higher is better: higher phones see the bounce better, so line and length are more accurate.")
                    note("Safety: a straight drive can come back at the phone. In the nets the back net protects it; in a match, film side-on if you'd rather not risk it.")
                }

                section("3. Side-on") {
                    SetupDiagram(setup: .sideOn)
                    steps(CameraSetup.sideOn.steps)
                    note("In the nets, put the lens right up against the side netting or through a gap. Mesh a little way in front of the lens blurs and can hide the ball. (Still to be checked at the nets.)")
                }

                section("4. Phone and camera settings") {
                    bullet("Recording in Crick Routes sets 240 frames per second for you. Check the fps chip is green.")
                    bullet("In the iPhone Camera app: Settings › Camera › Record Slo-mo › 1080p HD at 240 fps, then swipe to SLO-MO.")
                    bullet("Don't use 4K at 120 fps for ball tracking: 240 fps times the ball more finely.")
                    VStack(alignment: .leading, spacing: CRSpacing.xs) {
                        phoneRow("iPhone XS, XR, 11, SE (2nd gen and later)", "1080p at 240 fps")
                        phoneRow("iPhone 12 to 17, iPhone Air", "1080p at 240 fps")
                        phoneRow("iPhone 12 Pro to 17 Pro (and Pro Max)", "1080p at 240 fps, plus LiDAR for quicker calibration later")
                    }
                    .padding(.vertical, CRSpacing.xxs)
                    bullet("Bringing in a video you already shot? Use the original from Photos or Files. Don't send it through WhatsApp first: it shrinks the video and drops frames.")
                    bullet("240 fps uses about 0.5 GB a minute. Free up a few GB, charge the phone, and stop between overs if you can.")
                }

                section("5. Light") {
                    bullet("Daylight is best. Have the sun behind or beside the phone, never in the picture.")
                    bullet("Avoid low sun shining straight down the pitch into the lens.")
                    bullet("Floodlights work. Keep the lights themselves out of the picture.")
                    bullet("Indoor nets are often too dark for 240 fps. Turn on more lights, or expect some balls not to be measured.")
                }

                section("6. The ball") {
                    bullet("At night, a white or pink ball shows up best.")
                    bullet("In daylight any ball works; a newer ball is easier to see than an old, scuffed one.")
                    bullet("A tennis ball is fine. It's lighter and slows down more in the air, which matters for speed.")
                }

                section("Speed (beta)") {
                    bullet("Same place as the pitch map: tripod 3–4 m behind the bowler's stumps, 2–2.5 m high if you can.")
                    bullet("Record in Slo-mo at 240 fps. Speed needs the ball from the bowler's hand to where it lands.")
                    bullet("A ball that doesn't bounce (a full toss, a yorker into the batter) has no speed: the bounce tells the app how far the ball travelled.")
                    bullet("Every speed shows as a likely range, for example \"≈ 112 km/h · 104–120\". A higher phone and careful taps make the range narrower.")
                    note("Not checked against a radar gun yet, so treat speeds as estimates.")
                }
                .accessibilityIdentifier("guide.speed")

                section("7. Calibrate (pitch map and speed)") {
                    Text("Calibration tells the app exactly where the pitch is, so it can turn the picture into metres. After you record or pick a pitch map video, the app shows a still from it:")
                        .font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    bullet("Tap the bottom of the middle stump at the near end (the bowler's end), then the left and right ends of the popping crease there.")
                    bullet("Do the same at the far end (the batter's end).")
                    bullet("Hold your finger down to see a magnifier, and drag a point to fix it. An outline of the pitch shows whether the taps fit.")
                    bullet("If someone is standing in front of the stumps, pick another moment in the video.")
                    note("Don't move the phone while it records: one calibration covers the whole video. You can skip this step; length then says \"not measurable\".")
                }

                section("8. Before you record") {
                    ForEach(RecordingChecklist.Item.allCases) { item in
                        bullet(item.title)
                    }
                    bullet("Anyone else in the video is happy to be filmed.")
                    note("Ticks in the app are optional and never stop you recording.")
                }
            }
            .padding(CRSpacing.m)
        }
        .background(CRColor.background)
        .navigationTitle("How to record")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.s) {
            Text(title).font(CRFont.headline).foregroundStyle(CRColor.textPrimary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .crCard()
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
            Text("•").foregroundStyle(CRColor.accent).accessibilityHidden(true)
            Text(text).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func steps(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: CRSpacing.xs) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, text in
                HStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
                    Text("\(i + 1).").font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.accent)
                    Text(text).font(CRFont.callout).foregroundStyle(CRColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func phoneRow(_ phone: String, _ what: String) -> some View {
        CRAdaptiveStack(alignment: .firstTextBaseline, spacing: CRSpacing.xs) {
            Text(phone).font(CRFont.callout.weight(.semibold)).foregroundStyle(CRColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Text(what).font(CRFont.caption).foregroundStyle(CRColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The guide in a sheet, for opening it from inside the new-analysis flow.
struct HowToRecordSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            HowToRecordGuide()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }.accessibilityIdentifier("howToRecord.done")
                    }
                }
        }
        .tint(CRColor.accent)
    }
}
