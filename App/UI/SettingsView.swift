import AppKit
import CursorDuckerCore
import SwiftUI

public enum SettingsTab: String, CaseIterable, Identifiable {
    case pointer
    case spotlight
    case magnification
    case annotation
    case shortcuts
    case sharing

    public var id: String { rawValue }

    var title: String {
        switch self {
        case .pointer: return "Pointer"
        case .spotlight: return "Spotlight"
        case .magnification: return "Magnifier"
        case .annotation: return "Annotation"
        case .shortcuts: return "Shortcuts"
        case .sharing: return "General & Sharing"
        }
    }

    var systemImage: String {
        switch self {
        case .pointer: return "cursorarrow.click.2"
        case .spotlight: return "sun.max.fill"
        case .magnification: return "magnifyingglass"
        case .annotation: return "pencil.tip"
        case .shortcuts: return "keyboard"
        case .sharing: return "display.2"
        }
    }

    var badgeColor: Color {
        switch self {
        case .pointer: return Color(red: 1.0, green: 0.65, blue: 0.14)
        case .spotlight: return Color(red: 0.96, green: 0.56, blue: 0.16)
        case .magnification: return Color(red: 0.16, green: 0.62, blue: 0.98)
        case .annotation: return Color(red: 0.96, green: 0.34, blue: 0.44)
        case .shortcuts: return Color(red: 0.56, green: 0.40, blue: 0.96)
        case .sharing: return Color(red: 0.16, green: 0.74, blue: 0.48)
        }
    }
}

@MainActor
final class SettingsNavigationState: ObservableObject {
    @Published var selectedTab: SettingsTab

    init(selectedTab: SettingsTab = .pointer) {
        self.selectedTab = selectedTab
    }
}

struct SettingsView: View {
    @ObservedObject var controller: AppController
    @ObservedObject var navState: SettingsNavigationState
    var onChooseScreenshotFolder: (() -> Void)?

    init(
        controller: AppController,
        navState: SettingsNavigationState = SettingsNavigationState(),
        onChooseScreenshotFolder: (() -> Void)? = nil
    ) {
        self.controller = controller
        self.navState = navState
        self.onChooseScreenshotFolder = onChooseScreenshotFolder
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            Divider()
            detailContent
        }
        .frame(width: 780, height: 620)
        .clipped()
        .background(Color(nsColor: .windowBackgroundColor))
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(controller.settings.halo.color.swiftUIColor.opacity(0.20))
                        .frame(width: 30, height: 30)
                    Circle()
                        .strokeBorder(controller.settings.halo.color.swiftUIColor, lineWidth: 2.4)
                        .frame(width: 19, height: 19)
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text("CursorDucker")
                        .font(.system(size: 13.5, weight: .semibold))
                    Text("Presentation Studio")
                        .font(.system(size: 10.5))
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 14)
            .padding(.bottom, 10)

            ForEach(SettingsTab.allCases) { tab in
                sidebarRow(for: tab)
            }

            Spacer()

            VStack(alignment: .leading, spacing: 6) {
                Divider()
                HStack {
                    Circle()
                        .fill(controller.activeFlags.isAnyOverlayEnabled ? Color.green : Color.secondary.opacity(0.45))
                        .frame(width: 7, height: 7)
                    Text(controller.activeFlags.isAnyOverlayEnabled ? "Overlay Active" : "Idle (0% render)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
        }
        .padding(.horizontal, 8)
        .frame(width: 196)
        .frame(maxHeight: .infinity)
        .background(Color(nsColor: .controlBackgroundColor).opacity(0.65))
        .layoutPriority(1)
    }

    private func sidebarRow(for tab: SettingsTab) -> some View {
        let selected = navState.selectedTab == tab
        let active = isTabFeatureActive(tab)

        return Button {
            navState.selectedTab = tab
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(selected ? tab.badgeColor : tab.badgeColor.opacity(0.16))
                        .frame(width: 24, height: 24)
                    Image(systemName: tab.systemImage)
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundColor(selected ? .white : tab.badgeColor)
                }

                Text(tab.title)
                    .font(.system(size: 12.5, weight: selected ? .semibold : .medium))
                    .foregroundColor(selected ? .primary : .primary.opacity(0.85))

                Spacer()

                if active {
                    Circle()
                        .fill(tab.badgeColor)
                        .frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(0.15) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private func isTabFeatureActive(_ tab: SettingsTab) -> Bool {
        switch tab {
        case .pointer: return controller.isHighlighterEnabled
        case .spotlight: return controller.isSpotlightEnabled
        case .magnification: return controller.isMagnificationEnabled
        case .annotation: return controller.isAnnotationEnabled
        case .shortcuts, .sharing: return false
        }
    }

    // MARK: - Detail Container

    @ViewBuilder
    private var detailContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                switch navState.selectedTab {
                case .pointer: pointerTab
                case .spotlight: spotlightTab
                case .magnification: magnificationTab
                case .annotation: annotationTab
                case .shortcuts: shortcutsTab
                case .sharing: sharingAndGeneralTab
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
        }
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }

    // MARK: - Pointer Tab

    private var pointerTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "Pointer Highlighter",
                subtitle: "Highlight your cursor hotspot with studio glow, contrast rims, and clear click ripples.",
                toggleTitle: controller.isHighlighterEnabled ? "Active" : "Enable",
                isOn: Binding(
                    get: { controller.isHighlighterEnabled },
                    set: { controller.setHighlighterEnabled($0) }
                )
            )

            SettingsCard(title: "Live Stage Preview") {
                HaloPreviewView(settings: controller.settings.halo)
            }

            SettingsCard(title: "Fun Pointer Mode") {
                VStack(alignment: .leading, spacing: 12) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                        ForEach(FunPointerStyle.allCases) { style in
                            let selected = controller.settings.halo.funPointer == style
                            Button {
                                controller.updateSettings { $0.halo.funPointer = style }
                            } label: {
                                HStack(spacing: 5) {
                                    FunPointerIconView(style: style, size: 15, lineWidth: selected ? 1.55 : 1.3)
                                        .foregroundColor(selected ? .accentColor : .primary.opacity(0.8))
                                        .frame(width: 17, height: 17)
                                    Text(style.displayName)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundColor(.primary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 7)
                                .background(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .fill(selected ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.035))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(
                                            selected ? Color.accentColor : Color.primary.opacity(0.08),
                                            lineWidth: selected ? 1.4 : 1
                                        )
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if controller.settings.halo.funPointer != .none {
                        LabeledSliderRow(
                            title: "Pointer Size",
                            valueText: String(format: "%.1fx", controller.settings.halo.funPointerScale),
                            value: Binding(
                                get: { Double(controller.settings.halo.funPointerScale) },
                                set: { val in controller.updateSettings { $0.halo.funPointerScale = CGFloat(val) } }
                            ),
                            range: Double(HaloSettings.minFunPointerScale)...Double(HaloSettings.maxFunPointerScale),
                            step: 0.1
                        )

                        if controller.settings.halo.funPointer.supportsStickToggle {
                            Toggle("Show teacher's pointer stick", isOn: Binding(
                                get: { controller.settings.halo.showPointerStick },
                                set: { val in controller.updateSettings { $0.halo.showPointerStick = val } }
                            ))
                        }

                        Toggle("Also show halo ring around tip", isOn: Binding(
                            get: { controller.settings.halo.showHaloWithFunPointer },
                            set: { val in controller.updateSettings { $0.halo.showHaloWithFunPointer = val } }
                        ))

                        if controller.settings.halo.funPointer == .customEmoji {
                            HStack(spacing: 6) {
                                Text("Emoji")
                                    .font(.caption.weight(.semibold))
                                    .foregroundColor(.secondary)
                                ForEach(["😊", "😎", "🔥", "⭐", "🎯", "⚡", "👆", "🐾", "🐸", "🦆"], id: \.self) { emoji in
                                    let active = controller.settings.halo.customPointerEmoji == emoji
                                    Button(emoji) {
                                        controller.updateSettings { $0.halo.customPointerEmoji = emoji }
                                    }
                                    .buttonStyle(.plain)
                                    .font(.system(size: 16))
                                    .frame(width: 28, height: 28)
                                    .background(active ? Color.accentColor.opacity(0.22) : Color.primary.opacity(0.045))
                                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                                }
                                TextField("", text: Binding(
                                    get: { controller.settings.halo.customPointerEmoji },
                                    set: { val in
                                        let trimmed = val.trimmingCharacters(in: .whitespacesAndNewlines)
                                        if !trimmed.isEmpty {
                                            controller.updateSettings { $0.halo.customPointerEmoji = String(trimmed.prefix(2)) }
                                        }
                                    }
                                ))
                                .frame(width: 40)
                                .textFieldStyle(.roundedBorder)
                            }
                        }
                    }
                }
            }

            SettingsCard(title: "Curated Studio Presets") {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 10)], spacing: 10) {
                    ForEach(HaloPreset.curated) { preset in
                        let isSelected = controller.settings.halo.color == preset.color &&
                            controller.settings.halo.visualStyle == preset.style
                        Button {
                            controller.updateSettings { preset.apply(to: &$0.halo) }
                        } label: {
                            HStack(spacing: 10) {
                                ZStack {
                                    if preset.style == .gradientRing {
                                        Circle()
                                            .strokeBorder(
                                                LinearGradient(
                                                    colors: [preset.color.swiftUIColor, preset.gradientEndColor.swiftUIColor],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ),
                                                lineWidth: 3.2
                                            )
                                            .frame(width: 24, height: 24)
                                    } else {
                                        Circle()
                                            .fill(preset.color.swiftUIColor.opacity(preset.innerFillOpacity > 0 ? 0.25 : 0.05))
                                            .frame(width: 24, height: 24)
                                            .overlay(
                                                Circle()
                                                    .strokeBorder(preset.color.swiftUIColor, lineWidth: 2.8)
                                            )
                                    }
                                }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundColor(.primary)
                                    Text(preset.style.displayName)
                                        .font(.system(size: 10))
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(isSelected ? Color.accentColor.opacity(0.14) : Color.primary.opacity(0.035))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .strokeBorder(
                                        isSelected ? Color.accentColor : Color.primary.opacity(0.08),
                                        lineWidth: isSelected ? 1.4 : 1
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            SettingsCard(title: "Visibility Mode") {
                VStack(alignment: .leading, spacing: 10) {
                    Picker("Mode", selection: Binding(
                        get: { controller.settings.halo.visibilityMode },
                        set: { mode in controller.updateSettings { $0.halo.visibilityMode = mode } }
                    )) {
                        ForEach(VisibilityMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()

                    Text(controller.settings.halo.visibilityMode.subtitle)
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Toggle("Hold ⌘ + ⇧ and move cursor to anchor & drag-resize highlight", isOn: Binding(
                        get: { controller.settings.halo.holdCommandShiftToHighlight },
                        set: { val in controller.updateSettings { $0.halo.holdCommandShiftToHighlight = val } }
                    ))

                    Toggle("Hold Fn + ⌃ and move cursor to draw a live callout arrow", isOn: Binding(
                        get: { controller.settings.halo.holdFnControlForArrow },
                        set: { val in controller.updateSettings { $0.halo.holdFnControlForArrow = val } }
                    ))

                    if controller.settings.halo.visibilityMode == .whileMoving {
                        LabeledSliderRow(
                            title: "Idle Hide Delay",
                            valueText: String(format: "%.1f s", controller.settings.halo.idleHideDelay),
                            value: Binding(
                                get: { controller.settings.halo.idleHideDelay },
                                set: { val in controller.updateSettings { $0.halo.idleHideDelay = val } }
                            ),
                            range: HaloSettings.minIdleDelay...HaloSettings.maxIdleDelay,
                            step: 0.2
                        )
                    }
                }
            }

            SettingsCard(title: "Highlight Design & Craft") {
                VStack(alignment: .leading, spacing: 12) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Style")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Picker("Style", selection: Binding(
                            get: { controller.settings.halo.visualStyle },
                            set: { val in controller.updateSettings { $0.halo.visualStyle = val } }
                        )) {
                            ForEach(HaloVisualStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Shape")
                            .font(.caption.weight(.semibold))
                            .foregroundColor(.secondary)
                        Picker("Shape", selection: Binding(
                            get: { controller.settings.halo.shape },
                            set: { val in controller.updateSettings { $0.halo.shape = val } }
                        )) {
                            ForEach(HaloShape.allCases) { shape in
                                Text(shape.displayName).tag(shape)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    }

                    LabeledSliderRow(
                        title: "Diameter",
                        valueText: "\(Int(controller.settings.halo.diameter)) pt",
                        value: Binding(
                            get: { Double(controller.settings.halo.diameter) },
                            set: { val in controller.updateSettings { $0.halo.diameter = CGFloat(val) } }
                        ),
                        range: Double(HaloSettings.minDiameter)...Double(HaloSettings.maxDiameter),
                        step: 2
                    )

                    LabeledSliderRow(
                        title: "Outline Thickness",
                        valueText: String(format: "%.1f pt", controller.settings.halo.outlineThickness),
                        value: Binding(
                            get: { Double(controller.settings.halo.outlineThickness) },
                            set: { val in controller.updateSettings { $0.halo.outlineThickness = CGFloat(val) } }
                        ),
                        range: Double(HaloSettings.minOutlineThickness)...Double(HaloSettings.maxOutlineThickness),
                        step: 0.5
                    )

                    LabeledSliderRow(
                        title: "Opacity",
                        valueText: "\(Int(controller.settings.halo.opacity * 100))%",
                        value: Binding(
                            get: { controller.settings.halo.opacity },
                            set: { val in controller.updateSettings { $0.halo.opacity = val } }
                        ),
                        range: 0.15...1.0,
                        step: 0.05
                    )

                    LabeledSliderRow(
                        title: "Outer Glow Bloom",
                        valueText: "\(Int(controller.settings.halo.glowRadius)) pt",
                        value: Binding(
                            get: { Double(controller.settings.halo.glowRadius) },
                            set: { val in controller.updateSettings { $0.halo.glowRadius = CGFloat(val) } }
                        ),
                        range: 0...26,
                        step: 1
                    )

                    if controller.settings.halo.visualStyle != .crispRing {
                        LabeledSliderRow(
                            title: "Inner Tint Wash",
                            valueText: "\(Int(controller.settings.halo.innerFillOpacity * 100))%",
                            value: Binding(
                                get: { controller.settings.halo.innerFillOpacity },
                                set: { val in controller.updateSettings { $0.halo.innerFillOpacity = val } }
                            ),
                            range: 0...0.30,
                            step: 0.02
                        )
                    }

                    Toggle("High-contrast outer rim (improves visibility on bright slides)", isOn: Binding(
                        get: { controller.settings.halo.contrastRim },
                        set: { val in controller.updateSettings { $0.halo.contrastRim = val } }
                    ))

                    HStack(spacing: 20) {
                        ColorPicker("Accent Color", selection: colorBinding(\.halo.color), supportsOpacity: false)
                        if controller.settings.halo.visualStyle == .gradientRing {
                            ColorPicker("Gradient End", selection: colorBinding(\.halo.gradientEndColor), supportsOpacity: false)
                        }
                    }
                }
            }

            SettingsCard(title: "Click Feedback") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Show click ripples in Always Visible & While Moving", isOn: Binding(
                        get: { controller.settings.halo.animateClickFeedback },
                        set: { val in controller.updateSettings { $0.halo.animateClickFeedback = val } }
                    ))

                    Toggle("Stationary click indicator (Reduced Motion)", isOn: Binding(
                        get: { controller.settings.halo.useStationaryClickIndicator },
                        set: { val in controller.updateSettings { $0.halo.useStationaryClickIndicator = val } }
                    ))

                    HStack(spacing: 20) {
                        ColorPicker("Primary Click (1 Ring)", selection: colorBinding(\.halo.primaryClickColor), supportsOpacity: false)
                        ColorPicker("Secondary Click (2 Rings)", selection: colorBinding(\.halo.secondaryClickColor), supportsOpacity: false)
                    }
                }
            }
        }
    }

    // MARK: - Spotlight Tab

    private var spotlightTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "Spotlight",
                subtitle: "Dim the surrounding screen with a feathered beam around your pointer — zero permissions required.",
                toggleTitle: controller.isSpotlightEnabled ? "Active" : "Enable",
                isOn: Binding(
                    get: { controller.isSpotlightEnabled },
                    set: { controller.setSpotlightEnabled($0) }
                )
            )

            SettingsCard(title: "Live Spotlight Preview") {
                SpotlightPreviewView(settings: controller.settings.spotlight)
            }

            SettingsCard(title: "Beam & Darkness") {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Opening Shape", selection: Binding(
                        get: { controller.settings.spotlight.shape },
                        set: { val in controller.updateSettings { $0.spotlight.shape = val } }
                    )) {
                        ForEach(HaloShape.allCases) { shape in
                            Text(shape.displayName).tag(shape)
                        }
                    }
                    .pickerStyle(.segmented)

                    LabeledSliderRow(
                        title: "Opening Diameter",
                        valueText: "\(Int(controller.settings.spotlight.diameter)) pt",
                        value: Binding(
                            get: { Double(controller.settings.spotlight.diameter) },
                            set: { val in controller.updateSettings { $0.spotlight.diameter = CGFloat(val) } }
                        ),
                        range: Double(SpotlightSettings.minDiameter)...Double(SpotlightSettings.maxDiameter),
                        step: 8
                    )

                    LabeledSliderRow(
                        title: "Background Darkness",
                        valueText: "\(Int(controller.settings.spotlight.dimOpacity * 100))%",
                        value: Binding(
                            get: { controller.settings.spotlight.dimOpacity },
                            set: { val in controller.updateSettings { $0.spotlight.dimOpacity = val } }
                        ),
                        range: 0.15...0.90,
                        step: 0.05
                    )

                    LabeledSliderRow(
                        title: "Soft Edge Feathering",
                        valueText: "\(Int(controller.settings.spotlight.featherRadius)) pt",
                        value: Binding(
                            get: { Double(controller.settings.spotlight.featherRadius) },
                            set: { val in controller.updateSettings { $0.spotlight.featherRadius = CGFloat(val) } }
                        ),
                        range: 0...44,
                        step: 2
                    )

                    LabeledSliderRow(
                        title: "Rim Thickness",
                        valueText: String(format: "%.1f pt", controller.settings.spotlight.borderThickness),
                        value: Binding(
                            get: { Double(controller.settings.spotlight.borderThickness) },
                            set: { val in controller.updateSettings { $0.spotlight.borderThickness = CGFloat(val) } }
                        ),
                        range: 0...6,
                        step: 0.5
                    )

                    Toggle("Dim secondary displays too", isOn: Binding(
                        get: { controller.settings.spotlight.dimAllDisplays },
                        set: { val in controller.updateSettings { $0.spotlight.dimAllDisplays = val } }
                    ))
                }
            }
        }
    }

    // MARK: - Magnification Tab

    private var magnificationTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "Magnification",
                subtitle: "Zoom into code, UI details, or charts with a pointer lens or full-screen zoom.",
                toggleTitle: controller.isMagnificationEnabled ? "Active" : "Enable",
                isOn: Binding(
                    get: { controller.isMagnificationEnabled },
                    set: { controller.setMagnificationEnabled($0) }
                )
            )

            SettingsCard(title: "Lens & Zoom Controls") {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("Mode", selection: Binding(
                        get: { controller.settings.magnification.mode },
                        set: { val in controller.updateSettings { $0.magnification.mode = val } }
                    )) {
                        ForEach(MagnificationMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                    .pickerStyle(.segmented)

                    if controller.settings.magnification.mode == .lens {
                        Picker("Lens Shape", selection: Binding(
                            get: { controller.settings.magnification.lensShape },
                            set: { val in controller.updateSettings { $0.magnification.lensShape = val } }
                        )) {
                            ForEach(MagnifierLensShape.allCases) { shape in
                                Text(shape.displayName).tag(shape)
                            }
                        }
                        .pickerStyle(.segmented)

                        LabeledSliderRow(
                            title: "Lens Diameter",
                            valueText: "\(Int(controller.settings.magnification.lensDiameter)) pt",
                            value: Binding(
                                get: { Double(controller.settings.magnification.lensDiameter) },
                                set: { val in controller.updateSettings { $0.magnification.lensDiameter = CGFloat(val) } }
                            ),
                            range: Double(MagnificationSettings.minLensDiameter)...Double(MagnificationSettings.maxLensDiameter),
                            step: 8
                        )

                        Toggle("Dim surrounding screen", isOn: Binding(
                            get: { controller.settings.magnification.dimSurrounding },
                            set: { val in controller.updateSettings { $0.magnification.dimSurrounding = val } }
                        ))
                    }

                    LabeledSliderRow(
                        title: "Magnification Factor",
                        valueText: String(format: "%.2fx", controller.settings.magnification.zoomFactor),
                        value: Binding(
                            get: { Double(controller.settings.magnification.zoomFactor) },
                            set: { val in controller.updateSettings { $0.magnification.zoomFactor = CGFloat(val) } }
                        ),
                        range: Double(MagnificationSettings.minZoomFactor)...Double(MagnificationSettings.maxZoomFactor),
                        step: 0.25
                    )

                    ColorPicker("Lens Border Color", selection: colorBinding(\.magnification.borderColor), supportsOpacity: false)
                }
            }

            SettingsCard(title: "On-Demand Permission") {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield")
                        .font(.title3)
                        .foregroundColor(.accentColor)
                    Text("Magnification uses ScreenCaptureKit with self-exclusion and only requests Screen Recording permission when you activate it.")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    // MARK: - Annotation Tab

    private var annotationTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "Screen Annotation & Whiteboard",
                subtitle: "Draw over slides, PDFs, or code with vector tools, auto-erase, and Fn pass-through.",
                toggleTitle: controller.isAnnotationEnabled ? "Active" : "Enable",
                isOn: Binding(
                    get: { controller.isAnnotationEnabled },
                    set: { controller.setAnnotationEnabled($0) }
                )
            )

            SettingsCard(title: "Ink, Favorite Colors & Text") {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text("5 Favorite Colors")
                            .font(.body)
                        Spacer()
                        ForEach(0..<5, id: \.self) { index in
                            ColorPicker("", selection: favoriteColorBinding(index: index), supportsOpacity: false)
                                .labelsHidden()
                        }
                    }

                    Toggle("Random Gradient Strokes", isOn: Binding(
                        get: { controller.settings.annotation.useRandomGradient },
                        set: { val in controller.updateSettings { $0.annotation.useRandomGradient = val } }
                    ))

                    LabeledSliderRow(
                        title: "Stroke Thickness",
                        valueText: "\(Int(controller.settings.annotation.lineWidth)) pt",
                        value: Binding(
                            get: { Double(controller.settings.annotation.lineWidth) },
                            set: { val in controller.updateSettings { $0.annotation.lineWidth = CGFloat(val) } }
                        ),
                        range: Double(AnnotationSettings.minLineWidth)...Double(AnnotationSettings.maxLineWidth),
                        step: 1
                    )

                    LabeledSliderRow(
                        title: "Default Text Size",
                        valueText: "\(Int(controller.settings.annotation.textFontSize)) pt",
                        value: Binding(
                            get: { Double(controller.settings.annotation.textFontSize) },
                            set: { val in controller.updateSettings { $0.annotation.textFontSize = CGFloat(val) } }
                        ),
                        range: 14...96,
                        step: 2
                    )

                    Toggle("Show placeholder text when placing text", isOn: Binding(
                        get: { controller.settings.annotation.showTextPlaceholder },
                        set: { val in controller.updateSettings { $0.annotation.showTextPlaceholder = val } }
                    ))
                }
            }

            SettingsCard(title: "Trackpad Touch Drawing (No Click Required)") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Draw directly by touching trackpad with 1 finger", isOn: Binding(
                        get: { controller.settings.annotation.touchDrawEnabled },
                        set: { val in controller.updateSettings { $0.annotation.touchDrawEnabled = val } }
                    ))

                    if controller.settings.annotation.touchDrawEnabled {
                        Picker("Trackpad Mode", selection: Binding(
                            get: { controller.settings.annotation.trackpadDrawMode },
                            set: { val in controller.updateSettings { $0.annotation.trackpadDrawMode = val } }
                        )) {
                            ForEach(TrackpadDrawMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(controller.settings.annotation.trackpadDrawMode.subtitle)
                            .font(.caption)
                            .foregroundColor(.secondary)

                        if controller.settings.annotation.trackpadDrawMode == .tabletSurface {
                            LabeledSliderRow(
                                title: "Tablet Area Size",
                                valueText: "\(Int(controller.settings.annotation.tabletRegionScale * 100))%",
                                value: Binding(
                                    get: { controller.settings.annotation.tabletRegionScale },
                                    set: { val in controller.updateSettings { $0.annotation.tabletRegionScale = val } }
                                ),
                                range: 0.25...0.85,
                                step: 0.05
                            )
                        }
                    }
                }
            }

            SettingsCard(title: "Session Behavior & Whiteboard") {
                VStack(alignment: .leading, spacing: 10) {
                    Toggle("Auto-erase strokes", isOn: Binding(
                        get: { controller.settings.annotation.autoEraseEnabled },
                        set: { val in controller.updateSettings { $0.annotation.autoEraseEnabled = val } }
                    ))

                    if controller.settings.annotation.autoEraseEnabled {
                        LabeledSliderRow(
                            title: "Auto-Erase Delay",
                            valueText: String(format: "%.1f s", controller.settings.annotation.autoEraseDelay),
                            value: Binding(
                                get: { controller.settings.annotation.autoEraseDelay },
                                set: { val in controller.updateSettings { $0.annotation.autoEraseDelay = val } }
                            ),
                            range: 1.0...15.0,
                            step: 0.5
                        )
                    }

                    Toggle("Retain annotations across sessions", isOn: Binding(
                        get: { controller.settings.annotation.retainAcrossSessions },
                        set: { val in controller.updateSettings { $0.annotation.retainAcrossSessions = val } }
                    ))

                    Toggle("Interactive Mode (underlying app stays active until holding Fn)", isOn: Binding(
                        get: { controller.settings.annotation.interactiveMode },
                        set: { val in controller.updateSettings { $0.annotation.interactiveMode = val } }
                    ))

                    Toggle("Allow Caps Lock as pass-through toggle", isOn: Binding(
                        get: { controller.settings.annotation.capsLockToggleEnabled },
                        set: { val in controller.updateSettings { $0.annotation.capsLockToggleEnabled = val } }
                    ))

                    Toggle("Start annotation with floating palette hidden", isOn: Binding(
                        get: { controller.settings.annotation.startWithControlsHidden },
                        set: { val in controller.updateSettings { $0.annotation.startWithControlsHidden = val } }
                    ))

                    Toggle("Show current-tool indicator pill", isOn: Binding(
                        get: { controller.settings.annotation.showCurrentToolIndicator },
                        set: { val in controller.updateSettings { $0.annotation.showCurrentToolIndicator = val } }
                    ))

                    ColorPicker("Whiteboard Background", selection: colorBinding(\.annotation.whiteboardColor), supportsOpacity: false)
                }
            }
        }
    }

    // MARK: - Shortcuts Tab

    private var shortcutsTab: some View {
        let conflicts = controller.settings.shortcuts.detectConflicts()
        let conflictedActions = Set(conflicts.flatMap(\.actions))

        return VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "Keyboard Shortcuts",
                subtitle: "Zero-permission global hotkeys. Resize and zoom keys release automatically when overlays turn off."
            )

            if !conflicts.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                    Text("Duplicate shortcuts detected: \(conflicts.map { $0.binding.displayString }.joined(separator: ", "))")
                        .font(.callout.weight(.medium))
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }

            SettingsCard(title: "Global Feature Toggles") {
                VStack(spacing: 10) {
                    ForEach(ShortcutAction.allCases.filter { !$0.isDynamicResizeShortcut }) { action in
                        ShortcutRecorderView(
                            action: action,
                            binding: controller.settings.shortcuts.binding(for: action),
                            hasConflict: conflictedActions.contains(action)
                        ) { newBinding in
                            controller.updateSettings { $0.shortcuts.setBinding(newBinding, for: action) }
                        }
                        if action != .copyScreenshot {
                            Divider()
                        }
                    }
                }
            }

            SettingsCard(title: "Dynamic Resize & Zoom Shortcuts") {
                VStack(spacing: 10) {
                    ForEach(ShortcutAction.allCases.filter { $0.isDynamicResizeShortcut }) { action in
                        ShortcutRecorderView(
                            action: action,
                            binding: controller.settings.shortcuts.binding(for: action),
                            hasConflict: conflictedActions.contains(action)
                        ) { newBinding in
                            controller.updateSettings { $0.shortcuts.setBinding(newBinding, for: action) }
                        }
                        if action != .decreaseZoom {
                            Divider()
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button("Reset All Settings & Shortcuts to Defaults", role: .destructive) {
                    controller.resetSettingsToDefaults()
                }
                .buttonStyle(.bordered)
            }
        }
    }

    // MARK: - General & Sharing Tab

    private var sharingAndGeneralTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(
                title: "General & Screen Sharing",
                subtitle: "Configure menu bar/Dock visibility, screenshot folder, and remote viewer visibility tips."
            )

            SettingsCard(title: "App Presence & Screenshots") {
                VStack(alignment: .leading, spacing: 12) {
                    Toggle("Show Menu Bar Icon", isOn: Binding(
                        get: { controller.settings.preferences.showMenuBarIcon },
                        set: { val in
                            controller.updateSettings {
                                $0.preferences.showMenuBarIcon = val || !$0.preferences.showDockIcon
                            }
                        }
                    ))

                    Toggle("Show Dock Icon", isOn: Binding(
                        get: { controller.settings.preferences.showDockIcon },
                        set: { val in
                            controller.updateSettings {
                                $0.preferences.showDockIcon = val
                                if !val { $0.preferences.showMenuBarIcon = true }
                            }
                        }
                    ))

                    Divider()

                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Default Screenshot Folder")
                                .font(.body.weight(.medium))
                            Text(controller.settings.preferences.screenshotFolderDisplayPath ?? "Ask where to save (or copy to clipboard)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Choose Folder…") {
                            onChooseScreenshotFolder?()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }

            SettingsCard(title: "Remote Viewer Visibility Guide") {
                ScreenSharingGuideView()
            }
        }
    }

    // MARK: - Reusable Layout Helpers

    private func sectionHeader(
        title: String,
        subtitle: String,
        toggleTitle: String? = nil,
        isOn: Binding<Bool>? = nil
    ) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.system(size: 20, weight: .bold))
                Text(subtitle)
                    .font(.callout)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if let toggleTitle, let isOn {
                Toggle(toggleTitle, isOn: isOn)
                    .toggleStyle(.switch)
            }
        }
    }

    private func colorBinding(_ keyPath: WritableKeyPath<AppSettings, RGBAColor>) -> Binding<Color> {
        Binding(
            get: { controller.settings[keyPath: keyPath].swiftUIColor },
            set: { newColor in
                let rgba = RGBAColor(nsColor: NSColor(newColor))
                controller.updateSettings { $0[keyPath: keyPath] = rgba }
            }
        )
    }

    private func favoriteColorBinding(index: Int) -> Binding<Color> {
        Binding(
            get: { controller.settings.annotation.favoriteColors[index].swiftUIColor },
            set: { newColor in
                let rgba = RGBAColor(nsColor: NSColor(newColor))
                controller.updateSettings { $0.annotation.favoriteColors[index] = rgba }
            }
        )
    }
}

private struct SettingsCard<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.system(size: 10.5, weight: .bold))
                .foregroundColor(.secondary)
                .tracking(0.5)

            VStack(alignment: .leading, spacing: 10) {
                content()
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
    }
}

private struct LabeledSliderRow: View {
    let title: String
    let valueText: String
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .frame(width: 136, alignment: .leading)
            Slider(value: $value, in: range, step: step)
            Text(valueText)
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 52, alignment: .trailing)
        }
    }
}
