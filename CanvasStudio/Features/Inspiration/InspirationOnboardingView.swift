// Ported unchanged from FashionAtelier-Fixed 3 (Features/Onboarding/OnboardingView.swift).
// Only clashing helper names carry an Insp prefix so both apps keep their own look.
import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var page = 0

    private struct Slide {
        let eyebrow: String
        let title: String
        let message: String
        let images: [ImageRef]
    }

    private let slides: [Slide] = [
        Slide(eyebrow: "01 · Inspiration Lab",
              title: "Collect what\ninspires you",
              message: "Import references, crop the exact detail you love and tag it with your own notes.",
              images: ["asset:insp_ruffle_cuff", "asset:insp_linen_drape", "asset:element_ruffle_cuff"]),
        Slide(eyebrow: "02 · Studio",
              title: "Develop your\ndesign story",
              message: "Every project brings its story, moodboard and sketches together in one presentation workspace.",
              images: ["asset:cover_moodboard", "asset:sketch_ruffle_blouse", "asset:insp_folded_linen"]),
        Slide(eyebrow: "03 · Portfolio",
              title: "Present your\nwork beautifully",
              message: "Add your best frames to a portfolio, arrange it yourself and export a PDF.",
              images: ["asset:insp_editorial_sketch", "asset:portfolio_cover_editorial", "asset:portfolio_cover_collection"])
    ]

    var body: some View {
        ZStack {
            InspTheme.ivory.ignoresSafeArea()
            if hSize == .compact {
                VStack(spacing: 24) {
                    collage.frame(height: 300)
                    textBlock
                }
                .padding(24)
            } else {
                HStack(spacing: 48) {
                    textBlock.frame(maxWidth: 440)
                    collage
                }
                .padding(56)
            }
        }
    }

    private var slide: Slide { slides[page] }

    private var textBlock: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(spacing: 10) {
                Text("A")
                    .font(.editorial(22, weight: .bold))
                    .foregroundStyle(InspTheme.softWhite)
                    .frame(width: 44, height: 44)
                    .background(InspTheme.burgundy, in: Circle())
                Text("App Name")
                    .font(.editorial(24, weight: .semibold))
                    .foregroundStyle(InspTheme.burgundy)
            }
            Spacer(minLength: 0)
            Text(slide.eyebrow.uppercased())
                .font(.system(size: 13, weight: .semibold))
                .tracking(1.2)
                .foregroundStyle(InspTheme.dustyRose)
            Text(slide.title)
                .font(.editorial(hSize == .compact ? 38 : 54, weight: .semibold))
                .foregroundStyle(InspTheme.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text(slide.message)
                .font(.system(size: 17))
                .foregroundStyle(InspTheme.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                ForEach(0..<slides.count, id: \.self) { index in
                    Button {
                        withAnimation { page = index }
                    } label: {
                        Capsule()
                            .fill(index == page ? InspTheme.burgundy : InspTheme.border)
                            .frame(width: index == page ? 28 : 10, height: 10)
                    }
                    .buttonStyle(.plain)
                }
            }

            HStack(spacing: 14) {
                Button {
                    if page < slides.count - 1 {
                        withAnimation { page += 1 }
                    } else {
                        store.data.hasOnboarded = true
                    }
                } label: {
                    HStack {
                        Text(page < slides.count - 1 ? "Next" : "Get Started")
                        Image(systemName: "arrow.right")
                    }
                }
                .buttonStyle(InspPrimaryButtonStyle())

                if page < slides.count - 1 {
                    Button("Skip") { store.data.hasOnboarded = true }
                        .buttonStyle(InspSecondaryButtonStyle())
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var collage: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            ZStack {
                InspCoverImage(ref: slide.images[0])
                    .frame(width: w * 0.58, height: h * 0.78)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .shadow(color: InspTheme.plum.opacity(0.15), radius: 20, y: 10)
                    .position(x: w * 0.34, y: h * 0.45)
                InspCoverImage(ref: slide.images[1])
                    .frame(width: w * 0.42, height: h * 0.46)
                    .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(InspTheme.softWhite, lineWidth: 6))
                    .shadow(color: InspTheme.plum.opacity(0.15), radius: 20, y: 10)
                    .position(x: w * 0.76, y: h * 0.3)
                InspCoverImage(ref: slide.images[2])
                    .frame(width: w * 0.36, height: h * 0.36)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(InspTheme.softWhite, lineWidth: 6))
                    .shadow(color: InspTheme.plum.opacity(0.15), radius: 20, y: 10)
                    .position(x: w * 0.7, y: h * 0.76)
            }
            .id(page)
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.4), value: page)
    }
}
