// Renders the icon brainstorm: a 1024 master per concept plus a preview sheet
// (home-screen sizes on light and dark wallpapers, and the iOS 18+ dark and tinted variants).
// Usage: see ../render.sh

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
    let options = jpeg ? [kCGImageDestinationLossyCompressionQuality: 0.84] as CFDictionary : nil
    CGImageDestinationAddImage(dest, image, options)
    CGImageDestinationFinalize(dest)
    print("wrote \(url.path)")
}

/// The icon as iOS shows it: masked to the continuous-corner squircle.
struct HomeIcon: View {
    let concept: IconConcept
    var variant: IconVariant = .standard
    var tint: Color? = nil
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.2237, style: .continuous)
        ZStack {
            switch variant {
            case .standard:
                IconMark(concept: concept)
            case .dark:
                LinearGradient(colors: [Color(white: 0.17), Color(white: 0.04)], startPoint: .top, endPoint: .bottom)
                IconMark(concept: concept, variant: .dark)
            case .tinted:
                let t = tint ?? .white
                LinearGradient(colors: [t.opacity(0.22), t.opacity(0.08)], startPoint: .top, endPoint: .bottom)
                    .background(Color.black)
                IconMark(concept: concept, variant: .tinted).colorMultiply(t)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.stroke(Color.white.opacity(0.08), lineWidth: 1))
    }
}

let sizes: [CGFloat] = [180, 120, 87, 58, 40]

struct Wallpaper: View {
    let dark: Bool
    let concept: IconConcept
    var body: some View {
        let ink = dark ? Color.white : Color.black
        VStack(alignment: .leading, spacing: 14) {
            Text(dark ? "Dark wallpaper" : "Light wallpaper")
                .font(.system(size: 18, weight: .semibold)).foregroundStyle(ink.opacity(0.7))
            HStack(alignment: .bottom, spacing: 28) {
                ForEach(sizes, id: \.self) { s in
                    VStack(spacing: 8) {
                        HomeIcon(concept: concept, size: s)
                            .shadow(color: .black.opacity(dark ? 0.4 : 0.18), radius: s / 18, y: s / 36)
                        Text("\(Int(s)) px").font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(ink.opacity(0.65))
                    }
                }
            }
            HStack(spacing: 22) {   // a home-screen row, icons at 60 pt @2x = 120 px
                ForEach(0..<4) { i in
                    VStack(spacing: 6) {
                        if i == 1 {
                            HomeIcon(concept: concept, size: 120)
                        } else {
                            RoundedRectangle(cornerRadius: 120 * 0.2237, style: .continuous)
                                .fill(ink.opacity(0.13)).frame(width: 120, height: 120)
                        }
                        Text(i == 1 ? "Crick Routes" : " ")
                            .font(.system(size: 22, weight: .regular)).foregroundStyle(ink)
                    }
                }
            }
            .padding(.top, 6)
        }
        .padding(28)
        .frame(width: 840, height: 520, alignment: .topLeading)
        .background(
            LinearGradient(colors: dark ? [Color(hex: 0x1B2433), Color(hex: 0x05070A)]
                                        : [Color(hex: 0xF1ECE0), Color(hex: 0xC8D5E4)],
                           startPoint: .topLeading, endPoint: .bottomTrailing))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}

struct Sheet: View {
    let concept: IconConcept
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            VStack(alignment: .leading, spacing: 6) {
                Text(concept.title).font(.system(size: 40, weight: .bold, design: .rounded))
                Text(concept.pitch).font(.system(size: 22)).foregroundStyle(.white.opacity(0.7))
            }
            .foregroundStyle(.white)
            HStack(spacing: 24) {
                Wallpaper(dark: false, concept: concept)
                Wallpaper(dark: true, concept: concept)
            }
            VStack(alignment: .leading, spacing: 14) {
                Text("iOS 18+ appearances (180 px and 58 px)")
                    .font(.system(size: 18, weight: .semibold)).foregroundStyle(.white.opacity(0.7))
                HStack(alignment: .bottom, spacing: 40) {
                    variantCell("Default", .standard, nil)
                    variantCell("Dark", .dark, nil)
                    variantCell("Tinted (amber)", .tinted, Color(hex: 0xFFC46B))
                    variantCell("Tinted (blue)", .tinted, Color(hex: 0x8CC8FF))
                }
            }
            .padding(28)
            .frame(width: 1704, alignment: .leading)
            .background(Color(hex: 0x111418))
            .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        }
        .padding(48)
        .frame(width: 1800, height: 1060, alignment: .topLeading)
        .background(Color(hex: Tok.bg))
    }

    func variantCell(_ label: String, _ v: IconVariant, _ tint: Color?) -> some View {
        VStack(spacing: 10) {
            HStack(alignment: .bottom, spacing: 16) {
                HomeIcon(concept: concept, variant: v, tint: tint, size: 180)
                HomeIcon(concept: concept, variant: v, tint: tint, size: 58)
            }
            Text(label).font(.system(size: 16, weight: .medium)).foregroundStyle(.white.opacity(0.7))
        }
    }
}

/// All four side by side at 120 px and 58 px, for a quick comparison.
struct Lineup: View {
    var body: some View {
        HStack(spacing: 56) {
            ForEach(IconConcept.allCases, id: \.self) { c in
                VStack(spacing: 14) {
                    HStack(alignment: .bottom, spacing: 18) {
                        HomeIcon(concept: c, size: 180)
                        HomeIcon(concept: c, size: 58)
                    }
                    Text(c.title).font(.system(size: 20, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .padding(48)
        .frame(width: 1400, height: 360)
        .background(LinearGradient(colors: [Color(hex: 0x1B2433), Color(hex: 0x05070A)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
    }
}

MainActor.assumeIsolated {
    for c in IconConcept.allCases {
        save(IconMark(concept: c), size: CGSize(width: 1024, height: 1024), to: "icon-\(c.slug).png")
        save(Sheet(concept: c), size: CGSize(width: 1800, height: 1060), to: "icon-\(c.slug)-preview.jpg", jpeg: true)
    }
    save(Lineup(), size: CGSize(width: 1400, height: 360), to: "icons-lineup.jpg", jpeg: true)
}
