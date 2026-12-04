import CursorDuckerCore
import SwiftUI

struct MenuBarPopoverView: View {
    @ObservedObject var controller: AppController

    private var activeCount: Int {
        [
            controller.isHighlighterEnabled,
            controller.isSpotlightEnabled,
            controller.isMagnificationEnabled,
            controller.isAnnotationEnabled
        ].filter { $0 }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            headerSection

            if let message = controller.statusMessage {
                HStack(spacing: 6) {
                    Image(systemName: "info.circle.fill")
                        .foregroundColor(.accentColor)
                    Text(message)
                        .font(.caption)
                        .lineLimit(2)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.accentColor.opacity(0.10))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            // 2x2 Control Center feature tiles
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                FeatureTileButton(
                    title: "Pointer",
                    subtitle: controller.settings.halo.visibilityMode.shortLabel,
                    systemImage: "cursorarrow.click.2",
                    accentColor: controller.settings.halo.color.swiftUIColor,
                    shortcut: controller.settings.shortcuts.binding(for: .toggleHighlighter)?.displayString,
                    isActive: controller.isHighlighterEnabled
                ) {
                    controller.toggleHighlighter()
                }

                FeatureTileButton(
                    title: "Spotlight",
                    subtitle: "\(Int(controller.settings.spotlight.dimOpacity * 100))% dim",
                    systemImage: "sun.max.fill",
                    accentColor: Color(red: 0.96, green: 0.64, blue: 0.14),
                    shortcut: controller.settings.shortcuts.binding(for: .toggleSpotlight)?.displayString,
                    isActive: controller.isSpotlightEnabled
                ) {
                    controller.toggleSpotlight()
                }

                FeatureTileButton(
                    title: "Magnifier",
                    subtitle: String(format: "%.1fx zoom", controller.settings.magnification.zoomFactor),
                    systemImage: "magnifyingglass",
                    accentColor: Color(red: 0.18, green: 0.64, blue: 0.98),
                    shortcut: controller.settings.shortcuts.binding(for: .toggleMagnification)?.displayString,
                    isActive: controller.isMagnificationEnabled
                ) {
                    controller.toggleMagnification()
                }

                FeatureTileButton(
                    title: "Annotate",
                    subtitle: controller.settings.annotation.activeTool.displayName,
                    systemImage: "pencil.tip",
                    accentColor: Color(red: 0.96, green: 0.34, blue: 0.44),
                    shortcut: controller.settings.shortcuts.binding(for: .toggleAnnotation)?.displayString,
                    isActive: controller.isAnnotationEnabled
                ) {
                    controller.toggleAnnotation()
                }
            }

            // Whiteboard quick row
            Button {
                controller.toggleWhiteboard()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "rectangle.on.rectangle.angled")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(controller.isWhiteboardEnabled ? .white : .secondary)
                        .frame(width: 24, height: 24)
                        .background(controller.isWhiteboardEnabled ? Color.accentColor : Color.primary.opacity(0.08))
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))

                    Text("Whiteboard")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.primary)

                    Spacer()

                    if let shortcut = controller.settings.shortcuts.binding(for: .toggleWhiteboard)?.displayString {
                        ShortcutChip(text: shortcut)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(controller.isWhiteboardEnabled ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.045))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            controller.isWhiteboardEnabled ? Color.accentColor.opacity(0.45) : Color.primary.opacity(0.08),
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(.plain)

            // Quick Pointer Studio Card
            quickPointerCard

            // Footer actions
            HStack(spacing: 8) {
                Button {
                    controller.onOpenSettings?()
                } label: {
                    Label("Settings…", systemImage: "slider.horizontal.3")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Button {
                    controller.onOpenSharingGuide?()
                } label: {
                    Label("Sharing", systemImage: "display.2")
                        .font(.system(size: 12, weight: .medium))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)

                Spacer()

                Button("Quit") {
                    NSApp.terminate(nil)
                }
                .buttonStyle(.borderless)
                .font(.system(size: 12, weight: .medium))
                .foregroundColor(.secondary)
            }
        }
        .padding(14)
        .frame(width: 332)
    }

    private var headerSection: some View {
        HStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(controller.settings.halo.color.swiftUIColor.opacity(0.22))
                    .frame(width: 28, height: 28)
                Circle()
                    .strokeBorder(controller.settings.halo.color.swiftUIColor, lineWidth: 2.2)
                    .frame(width: 18, height: 18)
                Circle()
                    .fill(controller.activeFlags.isAnyOverlayEnabled ? controller.settings.halo.color.swiftUIColor : Color.secondary)
                    .frame(width: 4, height: 4)
            }

            VStack(alignment: .leading, spacing: 1) {
                Text("CursorDucker")
                    .font(.system(size: 13.5, weight: .semibold))
                Text(activeCount > 0 ? "\(activeCount) overlay\(activeCount > 1 ? "s" : "") active" : "Ready to present")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if controller.activeFlags.isAnyOverlayEnabled {
                Button {
                    controller.disableAllOverlays()
                } label: {
                    Text("All Off")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Color.red.opacity(0.14))
                        .foregroundColor(.red)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var quickPointerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("POINTER STYLE")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(.secondary)
                    .tracking(0.6)
                Spacer()
                Text(controller.settings.halo.visualStyle.displayName)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundColor(.secondary)
            }

            // Visibility Mode segmented pill
            Picker("Visibility Mode", selection: Binding(
                get: { controller.settings.halo.visibilityMode },
                set: { mode in controller.updateSettings { $0.halo.visibilityMode = mode } }
            )) {
                ForEach(VisibilityMode.allCases) { mode in
                    Text(mode.shortLabel).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .labelsHidden()

            // Quick Fun Pointer Strip (crisp monochrome outline icons)
            HStack(spacing: 4) {
                ForEach(FunPointerStyle.allCases) { style in
                    let isSelected = controller.settings.halo.funPointer == style
                    Button {
                        controller.updateSettings { $0.halo.funPointer = style }
                    } label: {
                        FunPointerIconView(style: style, size: 15, lineWidth: isSelected ? 1.55 : 1.3)
                            .foregroundColor(isSelected ? .accentColor : .primary.opacity(0.78))
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .background(isSelected ? Color.accentColor.opacity(0.20) : Color.primary.opacity(0.055))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.2)
                            )
                            .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .help(style.displayName)
                }
            }

            // One-click curated visual presets
            HStack(spacing: 8) {
                ForEach(HaloPreset.curated) { preset in
                    let isSelected = controller.settings.halo.color == preset.color &&
                        controller.settings.halo.visualStyle == preset.style
                    Button {
                        controller.updateSettings { preset.apply(to: &$0.halo) }
                    } label: {
                        ZStack {
                            if preset.style == .gradientRing {
                                Circle()
                                    .strokeBorder(
                                        LinearGradient(
                                            colors: [preset.color.swiftUIColor, preset.gradientEndColor.swiftUIColor],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        ),
                                        lineWidth: 3.5
                                    )
                                    .frame(width: 22, height: 22)
                            } else {
                                Circle()
                                    .fill(preset.color.swiftUIColor.opacity(preset.innerFillOpacity > 0 ? 0.28 : 0.06))
                                    .frame(width: 22, height: 22)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(preset.color.swiftUIColor, lineWidth: 3)
                                    )
                            }

                            if isSelected {
                                Circle()
                                    .strokeBorder(Color.primary, lineWidth: 1.5)
                                    .frame(width: 28, height: 28)
                            }
                        }
                        .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .help(preset.name)
                }
                Spacer(minLength: 0)
            }

            // Shape + Size controls
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(HaloShape.allCases) { shape in
                        let selected = controller.settings.halo.shape == shape
                        Button {
                            controller.updateSettings { $0.halo.shape = shape }
                        } label: {
                            Image(systemName: shape.symbolName)
                                .font(.system(size: 11.5, weight: .semibold))
                                .frame(width: 26, height: 22)
                                .background(selected ? Color.accentColor.opacity(0.22) : Color.clear)
                                .foregroundColor(selected ? .accentColor : .secondary)
                                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .help(shape.displayName)
                    }
                }
                .padding(2)
                .background(Color.primary.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                Slider(
                    value: Binding(
                        get: { Double(controller.settings.halo.diameter) },
                        set: { val in controller.updateSettings { $0.halo.diameter = CGFloat(val) } }
                    ),
                    in: Double(HaloSettings.minDiameter)...Double(HaloSettings.maxDiameter),
                    step: 2
                )

                Text("\(Int(controller.settings.halo.diameter))")
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundColor(.secondary)
                    .frame(width: 26, alignment: .trailing)
            }

            if controller.settings.halo.holdCommandShiftToHighlight {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.accentColor)
                    Text("Hold ⌘⇧ + move cursor to drag-size highlight")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
            }

            if controller.settings.halo.holdFnControlForArrow {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.down.left")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundColor(.accentColor)
                    Text("Hold Fn⌃ + move cursor to draw arrow")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(11)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.primary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.07), lineWidth: 1)
        )
    }
}

private struct FeatureTileButton: View {
    let title: String
    let subtitle: String
    let systemImage: String
    let accentColor: Color
    let shortcut: String?
    let isActive: Bool
    let action: () -> Void

    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    ZStack {
                        Circle()
                            .fill(isActive ? accentColor : Color.primary.opacity(0.08))
                            .frame(width: 28, height: 28)
                        Image(systemName: systemImage)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(isActive ? .white : .primary)
                    }
                    Spacer()
                    if let shortcut {
                        ShortcutChip(text: shortcut, highlighted: isActive, tint: accentColor)
                    }
                }

                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.system(size: 10.5))
                        .foregroundColor(isActive ? accentColor : .secondary)
                        .lineLimit(1)
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isActive ? accentColor.opacity(0.15) : Color.primary.opacity(isHovered ? 0.075 : 0.045))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        isActive ? accentColor.opacity(0.55) : Color.primary.opacity(0.08),
                        lineWidth: isActive ? 1.25 : 1
                    )
            )
            .animation(.easeOut(duration: 0.14), value: isActive)
        }
        .buttonStyle(.plain)
        .onHover { isHovered = $0 }
    }
}

private struct ShortcutChip: View {
    let text: String
    var highlighted: Bool = false
    var tint: Color = .accentColor

    var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
            .foregroundColor(highlighted ? tint : .secondary)
            .padding(.horizontal, 5)
            .padding(.vertical, 2)
            .background(highlighted ? tint.opacity(0.16) : Color.primary.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

extension VisibilityMode {
    var shortLabel: String {
        switch self {
        case .alwaysVisible: return "Always"
        case .whileMoving: return "Motion"
        case .clicksOnly: return "Clicks"
        }
    }
}

extension HaloShape {
    var symbolName: String {
        switch self {
        case .circle: return "circle"
        case .roundedSquare: return "app"
        case .diamond: return "diamond"
        }
    }
}
