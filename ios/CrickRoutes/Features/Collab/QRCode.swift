import SwiftUI
import UIKit
import AVFoundation
import CoreImage
import CoreImage.CIFilterBuiltins
import CRDesign

/// QR codes with CoreImage: making them, and reading them from a photo (the simulator and
/// camera-less fallback). Live scanning is `QRScannerView`.
enum QRCode {
    /// Level M holds 2,331 bytes; longer codes drop to L (2,953) so a whole T20 still fits.
    static func image(for string: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(string.utf8)
        filter.correctionLevel = string.utf8.count > 2331 ? "L" : "M"
        guard let output = filter.outputImage else { return nil }
        // Whole-pixel scaling keeps modules sharp.
        let scale = max(1, (1024 / output.extent.width).rounded(.down))
        let scaled = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        guard let cg = CIContext().createCGImage(scaled, from: scaled.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Every QR message found in `image`.
    static func messages(in image: UIImage) -> [String] {
        guard let ci = image.cgImage.map(CIImage.init(cgImage:)) ?? CIImage(image: image),
              let detector = CIDetector(ofType: CIDetectorTypeQRCode, context: nil, options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
        else { return [] }
        return detector.features(in: ci).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
    }

    static var hasCamera: Bool { AVCaptureDevice.default(for: .video) != nil }
}

/// A QR code on a white card with a quiet zone, black on white in both themes (scanners
/// expect it).
struct QRCodeCard: View {
    let code: String
    var caption: String?

    var body: some View {
        VStack(spacing: CRSpacing.xs) {
            if let image = QRCode.image(for: code) {
                Image(uiImage: image)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .padding(CRSpacing.m)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: CRRadius.card, style: .continuous))
                    .frame(maxWidth: 320)
                    .accessibilityLabel("QR code")
                    .accessibilityHint(caption ?? "")
            } else {
                Text("The QR code couldn't be drawn. Share it as a link instead.")
                    .font(CRFont.callout).foregroundStyle(CRColor.textSecondary)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Camera

/// Live QR scanning with AVFoundation metadata output. Reports the first code once.
struct QRScannerView: UIViewControllerRepresentable {
    let onCode: (String) -> Void
    var onUnavailable: (String) -> Void = { _ in }

    func makeUIViewController(context: Context) -> QRScannerController {
        let c = QRScannerController()
        c.onCode = onCode
        c.onUnavailable = onUnavailable
        return c
    }

    func updateUIViewController(_ controller: QRScannerController, context: Context) {}
}

final class QRScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
    var onCode: (String) -> Void = { _ in }
    var onUnavailable: (String) -> Void = { _ in }
    private let session = AVCaptureSession()
    private var preview: AVCaptureVideoPreviewLayer?
    private var reported = false

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .black
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: configure()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    if granted { self?.configure() } else { self?.onUnavailable("Camera access is off. Use a photo of the code, or paste it.") }
                }
            }
        default:
            onUnavailable("Camera access is off. Turn it on in Settings › Crick Routes, or use a photo of the code, or paste it.")
        }
    }

    private func configure() {
        guard let device = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            onUnavailable("No camera here. Use a photo of the code, or paste it.")
            return
        }
        session.addInput(input)
        let output = AVCaptureMetadataOutput()
        guard session.canAddOutput(output) else { onUnavailable("The camera couldn't read codes."); return }
        session.addOutput(output)
        output.setMetadataObjectsDelegate(self, queue: .main)
        output.metadataObjectTypes = [.qr]
        let layer = AVCaptureVideoPreviewLayer(session: session)
        layer.videoGravity = .resizeAspectFill
        layer.frame = view.bounds
        view.layer.addSublayer(layer)
        preview = layer
        nonisolated(unsafe) let session = session
        DispatchQueue.global(qos: .userInitiated).async { session.startRunning() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        preview?.frame = view.bounds
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        nonisolated(unsafe) let session = session
        DispatchQueue.global(qos: .userInitiated).async { session.stopRunning() }
    }

    nonisolated func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject], from connection: AVCaptureConnection) {
        let message = metadataObjects.compactMap { ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue }.first
        MainActor.assumeIsolated {
            guard let message, !reported else { return }
            reported = true
            onCode(message)
        }
    }

    /// Lets the next code through (after a rejected one).
    func reset() { reported = false }
}
