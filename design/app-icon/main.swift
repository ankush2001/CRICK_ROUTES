// Renders the shipped app icon (concept 2, "The Strip", picked by the founder on 2026-10-03)
// and the launch-screen mark, from the same drawing code as the brainstorm
// (../brainstorm/icon-generators/IconMarks.swift). Usage: bash design/app-icon/render.sh
//
// Writes, into the directory given as the first argument:
//   AppIcon.png          1024 x 1024, the normal icon (made opaque RGB by render.sh)
//   AppIcon-dark.png     1024 x 1024, iOS 18+ dark appearance: the mark on clear, the system draws the ground
//   AppIcon-tinted.png   1024 x 1024, iOS 18+ tinted appearance: greyscale mark on clear
//   LaunchMark@2x.png / @3x.png   the icon tile at 120 pt for the launch screen
//   small-sizes.jpg      the icon at 180, 120, 87, 58 and 40 px on light and dark grounds (a readability check)

import SwiftUI
import AppKit
import UniformTypeIdentifiers

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")

@MainActor
func save(_ view: some View, size: CGSize, scale: CGFloat = 1, to name: String, jpeg: Bool = false) {
    let renderer = ImageRenderer(content: view.frame(width: size.width, height: size.height))
    renderer.scale = scale
    guard let image = renderer.cgImage else { fatalError("render failed: \(name)") }
    let url = outDir.appendingPathComponent(name)
    let type = (jpeg ? UTType.jpeg : UTType.png).identifier as CFString
    guard let dest = CGImageDestinationCreateWithURL(url as CFURL, type, 1, nil) else { fatalError() }
    let options = jpeg ? [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary : nil
    CGImageDestinationAddImage(dest, image, options)
    CGImageDestinationFinalize(dest)
    print("wrote \(url.path)")
}

/// The icon as the home screen shows it: masked to the continuous-corner squircle.
struct Tile: View {
    let size: CGFloat
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
        IconMark(concept: .strip)
            .frame(width: size, height: size)
            .clipShape(shape)
            .overlay(shape.stroke(Color.white.opacity(0.08), lineWidth: max(1, size / 180)))
    }
}

struct SmallSizes: View {
    let sizes: [CGFloat] = [180, 120, 87, 58, 40]
    func row(dark: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 28) {
            ForEach(sizes, id: \.self) { s in
                VStack(spacing: 6) {
                    Tile(size: s)
                    Text("\(Int(s)) px").font(.system(size: 12, weight: .medium))
                        .foregroundStyle(dark ? Color.white.opacity(0.7) : Color.black.opacity(0.6))
                }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(dark ? Color(white: 0.08) : Color(hex: 0xF4F2EA))
    }
    var body: some View { VStack(spacing: 0) { row(dark: false); row(dark: true) } }
}

@MainActor func run() {
    let icon = CGSize(width: 1024, height: 1024)
    save(IconMark(concept: .strip), size: icon, to: "AppIcon.png")
    save(IconMark(concept: .strip, variant: .dark), size: icon, to: "AppIcon-dark.png")
    save(IconMark(concept: .strip, variant: .tinted), size: icon, to: "AppIcon-tinted.png")
    for scale in [2.0, 3.0] {
        save(Tile(size: 120), size: CGSize(width: 120, height: 120), scale: scale, to: "LaunchMark@\(Int(scale))x.png")
    }
    save(SmallSizes(), size: CGSize(width: 760, height: 520), scale: 1, to: "small-sizes.jpg", jpeg: true)
}

MainActor.assumeIsolated { run() }
