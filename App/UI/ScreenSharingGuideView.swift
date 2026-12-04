import SwiftUI

/// Concise, scannable guide for whole-display sharing, Keynote presentation setup, and privacy.
struct ScreenSharingGuideView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            guideRow(
                icon: "display.2",
                tint: .blue,
                title: "Share an Entire Display (Not a Single Window)",
                bullets: [
                    "Zoom / Google Meet / Teams / Slack: Choose Entire Screen or Desktop (or Zoom's Portion of Screen).",
                    "OBS Studio: Use macOS Screen Capture -> Display Capture instead of Window Capture.",
                    "QuickTime / macOS Screenshot (⌘⇧5): Record the entire display or selected region."
                ]
            )

            Divider()

            guideRow(
                icon: "play.rectangle.fill",
                tint: .orange,
                title: "Full-Screen Presentations (Keynote & PowerPoint)",
                bullets: [
                    "CursorDucker follows desktop Spaces and full-screen apps automatically.",
                    "In Keynote -> Settings -> Slideshow, enable \"Allow Mission Control, Dashboard, and others to use screen\"."
                ]
            )

            Divider()

            guideRow(
                icon: "hand.raised.fill",
                tint: .green,
                title: "Privacy & Zero-Permission Core",
                bullets: [
                    "Pointer Highlighter, Spotlight, Global Shortcuts, and Drawing work even with Screen Recording denied.",
                    "Screen Recording is only requested on demand for Magnification or Display Screenshots.",
                    "Preferences stay strictly local; no pointer positions or click history are ever retained."
                ]
            )
        }
    }

    private func guideRow(icon: String, tint: Color, title: String, bullets: [String]) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.14))
                    .frame(width: 30, height: 30)
                Image(systemName: icon)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundColor(tint)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                ForEach(bullets, id: \.self) { bullet in
                    Text("• \(bullet)")
                        .font(.system(size: 11.5))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
