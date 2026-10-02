import SwiftUI
import AVFoundation
import CRContract
import CRDesign

/// A linked net clip as a small thumbnail: a frame from the session's video at that ball (or its
/// first ball), with "Ball 3" or "Whole session" underneath. Tap opens the analysis at that ball.
/// A clip whose session was deleted stays, marked "Video deleted", until someone unlinks it.
struct NetClipThumbnail: View {
    let clip: LinkedClip
    /// Unlink this clip (nil when the viewer can't change links).
    var onRemove: (() -> Void)?
    @Environment(AppEnvironment.self) private var env
    @State private var image: CGImage?
    @State private var ballTitle: String?
    @State private var opening = false

    static let size = CGSize(width: 112, height: 63)

    var body: some View {
        Button { if clip.session != nil { opening = true } } label: {
            VStack(alignment: .leading, spacing: 4) {
                frame
                Text(caption).font(CRFont.caption.weight(.semibold)).foregroundStyle(CRColor.textPrimary).lineLimit(1)
                Text(detail).font(CRFont.caption).foregroundStyle(CRColor.textSecondary).lineLimit(1)
            }
            .frame(width: Self.size.width, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(clip.session == nil && onRemove == nil)
        .contextMenu {
            if let onRemove { Button(role: .destructive, action: onRemove) { Label("Unlink clip", systemImage: "paperclip.badge.ellipsis") } }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Net clip, \(caption), \(detail)")
        .accessibilityHint(clip.session == nil ? "" : "Opens the analysis at this ball")
        .accessibilityActions {
            if let onRemove { Button("Unlink clip", action: onRemove) }
        }
        .accessibilityIdentifier("netClip.\(clip.id)")
        .task(id: clip.id) { await load() }
        .sheet(isPresented: $opening) {
            NavigationStack {
                SessionAnalysisRoute(sessionId: clip.ref.sessionID, initialDeliveryID: clip.ref.deliveryID)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { opening = false } } }
            }
        }
    }

    private var caption: String {
        if clip.session == nil { return "Video deleted" }
        if clip.ref.deliveryID == nil { return "Whole session" }
        return ballTitle ?? "One ball"
    }

    private var detail: String {
        guard let s = clip.session else { return "Unlink to tidy up" }
        return s.date.formatted(.dateTime.day().month()) + (s.isSimulated ? " · Simulated" : "")
    }

    private var frame: some View {
        ZStack {
            RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous).fill(CRColor.turf)
            if let image {
                Image(decorative: image, scale: 1).resizable().scaledToFill()
                    .frame(width: Self.size.width, height: Self.size.height)
                    .clipShape(RoundedRectangle(cornerRadius: CRRadius.control, style: .continuous))
            } else {
                Image(systemName: clip.session == nil ? "video.slash" : "video")
                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(CRColor.textSecondary)
            }
            if clip.session != nil {
                Image(systemName: "play.circle.fill").font(.system(size: 20)).foregroundStyle(.white.opacity(0.9))
                    .shadow(radius: 2)
            }
        }
        .frame(width: Self.size.width, height: Self.size.height)
    }

    private func load() async {
        guard clip.session != nil, let result = try? await env.sessions.result(for: clip.ref.sessionID) else { return }
        let usable = result.deliveries.filter { $0.reviewState != .rejected }.sorted { $0.timing.start < $1.timing.start }
        let ball = clip.ref.deliveryID.flatMap { id in usable.first { $0.id == id } } ?? usable.first
        if clip.ref.deliveryID != nil { ballTitle = ball.map { "Ball \($0.index)" } ?? "Ball not found" }
        guard let url = env.sessions.videoURL(for: clip.ref.sessionID) else { return }
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: Self.size.width * 3, height: Self.size.height * 3)
        let seconds = ball.map(AnalysisModel.cueTime) ?? 0
        image = try? await generator.image(at: CMTime(seconds: seconds, preferredTimescale: 600)).image
    }
}
