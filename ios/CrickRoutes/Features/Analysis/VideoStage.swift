import SwiftUI
import CRDesign

/// Video area. Simulated sessions have no footage, so this shows the playback clock and the
/// ball being "played". The real `AVPlayer` layer slots in behind the same overlay.
struct VideoStage: View {
    let model: AnalysisModel

    var body: some View {
        ZStack {
            if let av = model.playback as? AVPlaybackController {
                PlayerLayerView(player: av.player)
            } else {
                LinearGradient(colors: [CRColor.turf, CRColor.background], startPoint: .top, endPoint: .bottom)
                VStack(spacing: 6) {
                    Image(systemName: "video.slash")
                        .font(.system(size: 22, weight: .medium))
                        .foregroundStyle(CRColor.textTertiary)
                    Text("No footage — example session")
                        .font(CRFont.caption)
                        .foregroundStyle(CRColor.textSecondary)
                }
            }

            VStack {
                HStack(alignment: .top) {
                    if let d = model.selected {
                        VStack(alignment: .leading, spacing: 0) {
                            CRMicroLabel("Ball", color: CRColor.textSecondary)
                            Text("\(d.index)")
                                .crNumberFont(30, weight: .bold)
                                .foregroundStyle(CRColor.textPrimary)
                                .contentTransition(.numericText())
                        }
                    }
                    Spacer()
                    Text(Copy.time(model.playback.currentTime))
                        .crNumberFont(15, weight: .medium)
                        .foregroundStyle(CRColor.textSecondary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .crGlass(in: Capsule())
                }
                Spacer()
                controls
            }
            .padding(CRSpacing.s)
        }
        .clipShape(RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
        .aspectRatio(16 / 9, contentMode: .fit)
        // The overlay lives inside a fixed 16:9 frame, so its text stops growing at XXXL.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private var controls: some View {
        HStack(spacing: CRSpacing.l) {
            Button { withAnimation(CRMotion.select) { model.step(-1) } } label: {
                Image(systemName: "backward.end.fill").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Previous ball")
            Button { model.togglePlay() } label: {
                Image(systemName: model.playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                    .contentTransition(.symbolEffect(.replace))
            }
            .accessibilityLabel(model.playback.isPlaying ? "Pause" : "Play")
            Button { withAnimation(CRMotion.select) { model.step(1) } } label: {
                Image(systemName: "forward.end.fill").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Next ball")
        }
        .font(.system(size: 17, weight: .semibold))
        .foregroundStyle(CRColor.textPrimary)
        .padding(.horizontal, 14).frame(height: 48)
        .crGlass(in: Capsule(), interactive: true)
    }
}
