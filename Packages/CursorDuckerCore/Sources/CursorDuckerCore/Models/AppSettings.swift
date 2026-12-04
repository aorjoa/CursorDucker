import CoreGraphics
import Foundation

public enum HaloShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case circle
    case roundedSquare
    case diamond

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .circle: return "Circle"
        case .roundedSquare: return "Rounded Square"
        case .diamond: return "Diamond"
        }
    }
}

public enum VisibilityMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case alwaysVisible
    case whileMoving
    case clicksOnly

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .alwaysVisible: return "Always Visible"
        case .whileMoving: return "While Moving"
        case .clicksOnly: return "Clicks Only"
        }
    }

    public var subtitle: String {
        switch self {
        case .alwaysVisible: return "Keep the halo visible until switched off"
        case .whileMoving: return "Show while moving and hide after idle delay"
        case .clicksOnly: return "Hide during movement and pulse on clicks"
        }
    }
}

public enum HaloVisualStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case softGlow
    case crispRing
    case gradientRing

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .softGlow: return "Soft Glow"
        case .crispRing: return "Crisp Ring"
        case .gradientRing: return "Gradient Ring"
        }
    }

    public var subtitle: String {
        switch self {
        case .softGlow: return "Luminous ring with ambient bloom & subtle wash"
        case .crispRing: return "Razor-sharp outline with completely clear center"
        case .gradientRing: return "Two-tone studio gradient ring with outer glow"
        }
    }
}

public struct HaloPreset: Identifiable, Equatable, Sendable {
    public let id: String
    public let name: String
    public let style: HaloVisualStyle
    public let shape: HaloShape
    public let color: RGBAColor
    public let gradientEndColor: RGBAColor
    public let primaryClickColor: RGBAColor
    public let secondaryClickColor: RGBAColor
    public let innerFillOpacity: Double
    public let glowRadius: CGFloat
    public let contrastRim: Bool

    public func apply(to settings: inout HaloSettings) {
        settings.visualStyle = style
        settings.shape = shape
        settings.color = color
        settings.gradientEndColor = gradientEndColor
        settings.primaryClickColor = primaryClickColor
        settings.secondaryClickColor = secondaryClickColor
        settings.innerFillOpacity = innerFillOpacity
        settings.glowRadius = glowRadius
        settings.contrastRim = contrastRim
    }

    public static let curated: [HaloPreset] = [
        HaloPreset(
            id: "studio-amber",
            name: "Studio Amber",
            style: .softGlow,
            shape: .circle,
            color: RGBAColor(red: 1.0, green: 0.72, blue: 0.14),
            gradientEndColor: .coral,
            primaryClickColor: .coral,
            secondaryClickColor: .sky,
            innerFillOpacity: 0.10,
            glowRadius: 12,
            contrastRim: true
        ),
        HaloPreset(
            id: "coral-focus",
            name: "Coral Ring",
            style: .crispRing,
            shape: .circle,
            color: RGBAColor(red: 0.98, green: 0.36, blue: 0.28),
            gradientEndColor: .amber,
            primaryClickColor: .coral,
            secondaryClickColor: .violet,
            innerFillOpacity: 0.0,
            glowRadius: 6,
            contrastRim: true
        ),
        HaloPreset(
            id: "electric-sky",
            name: "Electric Sky",
            style: .softGlow,
            shape: .circle,
            color: RGBAColor(red: 0.14, green: 0.64, blue: 1.0),
            gradientEndColor: .violet,
            primaryClickColor: .sky,
            secondaryClickColor: .amber,
            innerFillOpacity: 0.12,
            glowRadius: 14,
            contrastRim: true
        ),
        HaloPreset(
            id: "neon-prism",
            name: "Neon Prism",
            style: .gradientRing,
            shape: .circle,
            color: RGBAColor(red: 1.0, green: 0.34, blue: 0.56),
            gradientEndColor: RGBAColor(red: 0.42, green: 0.44, blue: 1.0),
            primaryClickColor: .magenta,
            secondaryClickColor: .sky,
            innerFillOpacity: 0.06,
            glowRadius: 14,
            contrastRim: true
        ),
        HaloPreset(
            id: "emerald-laser",
            name: "Emerald",
            style: .softGlow,
            shape: .roundedSquare,
            color: RGBAColor(red: 0.12, green: 0.82, blue: 0.52),
            gradientEndColor: .sky,
            primaryClickColor: .emerald,
            secondaryClickColor: .amber,
            innerFillOpacity: 0.10,
            glowRadius: 12,
            contrastRim: true
        ),
        HaloPreset(
            id: "minimal-ink",
            name: "Minimal",
            style: .crispRing,
            shape: .circle,
            color: RGBAColor(red: 0.96, green: 0.97, blue: 0.99),
            gradientEndColor: .sky,
            primaryClickColor: .coral,
            secondaryClickColor: .sky,
            innerFillOpacity: 0.0,
            glowRadius: 4,
            contrastRim: true
        )
    ]
}

public enum FunPointerStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case none
    case handStick
    case rubberDuck
    case magicWand
    case catPaw
    case laserWand
    case rocket
    case customEmoji

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .none: return "Halo Only"
        case .handStick: return "Pointer Hand"
        case .rubberDuck: return "Rubber Duck"
        case .magicWand: return "Magic Wand"
        case .catPaw: return "Cat Paw"
        case .laserWand: return "Laser Stick"
        case .rocket: return "Rocket"
        case .customEmoji: return "Emoji"
        }
    }

    public var symbolName: String {
        switch self {
        case .none: return "circle.dashed"
        case .handStick: return "hand.point.up"
        case .rubberDuck: return "bird"
        case .magicWand: return "wand.and.stars"
        case .catPaw: return "pawprint"
        case .laserWand: return "scope"
        case .rocket: return "paperplane"
        case .customEmoji: return "bird"
        }
    }

    public var badgeGlyph: String {
        switch self {
        case .none: return "◯"
        case .handStick: return "👆"
        case .rubberDuck: return "🦆"
        case .magicWand: return "🪄"
        case .catPaw: return "🐾"
        case .laserWand: return "🔴"
        case .rocket: return "🚀"
        case .customEmoji: return "🦆"
        }
    }

    public var supportsStickToggle: Bool {
        switch self {
        case .handStick, .rubberDuck, .catPaw, .customEmoji:
            return true
        case .none, .magicWand, .laserWand, .rocket:
            return false
        }
    }
}

public struct HaloSettings: Codable, Equatable, Sendable {
    public static let minDiameter: CGFloat = 16
    public static let maxDiameter: CGFloat = 480
    public static let maxGestureDiameter: CGFloat = 900
    public static let resizeStep: CGFloat = 8
    public static let minOutlineThickness: CGFloat = 1
    public static let maxOutlineThickness: CGFloat = 16
    public static let minFunPointerScale: CGFloat = 0.5
    public static let maxFunPointerScale: CGFloat = 2.2
    public static let minIdleDelay: TimeInterval = 0.2
    public static let maxIdleDelay: TimeInterval = 10.0

    public var shape: HaloShape
    public var visualStyle: HaloVisualStyle
    public var visibilityMode: VisibilityMode
    public var diameter: CGFloat
    public var outlineThickness: CGFloat
    public var opacity: Double
    public var color: RGBAColor
    public var gradientEndColor: RGBAColor
    public var innerFillOpacity: Double
    public var glowRadius: CGFloat
    public var contrastRim: Bool
    public var idleHideDelay: TimeInterval
    public var primaryClickColor: RGBAColor
    public var secondaryClickColor: RGBAColor
    public var animateClickFeedback: Bool
    public var useStationaryClickIndicator: Bool
    public var holdCommandShiftToHighlight: Bool
    public var holdFnControlForArrow: Bool
    public var funPointer: FunPointerStyle
    public var funPointerScale: CGFloat
    public var showPointerStick: Bool
    public var showHaloWithFunPointer: Bool
    public var customPointerEmoji: String

    public init(
        shape: HaloShape = .circle,
        visualStyle: HaloVisualStyle = .softGlow,
        visibilityMode: VisibilityMode = .alwaysVisible,
        diameter: CGFloat = 48,
        outlineThickness: CGFloat = 3,
        opacity: Double = 0.92,
        color: RGBAColor = .amber,
        gradientEndColor: RGBAColor = .coral,
        innerFillOpacity: Double = 0.10,
        glowRadius: CGFloat = 12,
        contrastRim: Bool = true,
        idleHideDelay: TimeInterval = 1.0,
        primaryClickColor: RGBAColor = .coral,
        secondaryClickColor: RGBAColor = .sky,
        animateClickFeedback: Bool = true,
        useStationaryClickIndicator: Bool = false,
        holdCommandShiftToHighlight: Bool = true,
        holdFnControlForArrow: Bool = true,
        funPointer: FunPointerStyle = .none,
        funPointerScale: CGFloat = 1.0,
        showPointerStick: Bool = true,
        showHaloWithFunPointer: Bool = false,
        customPointerEmoji: String = "🦆"
    ) {
        self.shape = shape
        self.visualStyle = visualStyle
        self.visibilityMode = visibilityMode
        self.diameter = Self.clampDiameter(diameter)
        self.outlineThickness = Self.clampOutlineThickness(outlineThickness)
        self.opacity = min(max(opacity, 0.1), 1.0)
        self.color = color
        self.gradientEndColor = gradientEndColor
        self.innerFillOpacity = min(max(innerFillOpacity, 0.0), 0.35)
        self.glowRadius = min(max(glowRadius, 0.0), 28.0)
        self.contrastRim = contrastRim
        self.idleHideDelay = min(max(idleHideDelay, Self.minIdleDelay), Self.maxIdleDelay)
        self.primaryClickColor = primaryClickColor
        self.secondaryClickColor = secondaryClickColor
        self.animateClickFeedback = animateClickFeedback
        self.useStationaryClickIndicator = useStationaryClickIndicator
        self.holdCommandShiftToHighlight = holdCommandShiftToHighlight
        self.holdFnControlForArrow = holdFnControlForArrow
        self.funPointer = funPointer
        self.funPointerScale = Self.clampFunPointerScale(funPointerScale)
        self.showPointerStick = showPointerStick
        self.showHaloWithFunPointer = showHaloWithFunPointer
        self.customPointerEmoji = customPointerEmoji.isEmpty ? "🦆" : String(customPointerEmoji.prefix(2))
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let shape = try c.decodeIfPresent(HaloShape.self, forKey: .shape) ?? .circle
        let visualStyle = try c.decodeIfPresent(HaloVisualStyle.self, forKey: .visualStyle) ?? .softGlow
        let visibilityMode = try c.decodeIfPresent(VisibilityMode.self, forKey: .visibilityMode) ?? .alwaysVisible
        let diameter = try c.decodeIfPresent(CGFloat.self, forKey: .diameter) ?? 48
        let outlineThickness = try c.decodeIfPresent(CGFloat.self, forKey: .outlineThickness) ?? 3
        let opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 0.92
        let color = try c.decodeIfPresent(RGBAColor.self, forKey: .color) ?? .amber
        let gradientEndColor = try c.decodeIfPresent(RGBAColor.self, forKey: .gradientEndColor) ?? .coral
        let innerFillOpacity = try c.decodeIfPresent(Double.self, forKey: .innerFillOpacity) ?? 0.10
        let glowRadius = try c.decodeIfPresent(CGFloat.self, forKey: .glowRadius) ?? 12
        let contrastRim = try c.decodeIfPresent(Bool.self, forKey: .contrastRim) ?? true
        let idleHideDelay = try c.decodeIfPresent(TimeInterval.self, forKey: .idleHideDelay) ?? 1.0
        let primaryClickColor = try c.decodeIfPresent(RGBAColor.self, forKey: .primaryClickColor) ?? .coral
        let secondaryClickColor = try c.decodeIfPresent(RGBAColor.self, forKey: .secondaryClickColor) ?? .sky
        let animateClickFeedback = try c.decodeIfPresent(Bool.self, forKey: .animateClickFeedback) ?? true
        let useStationaryClickIndicator = try c.decodeIfPresent(Bool.self, forKey: .useStationaryClickIndicator) ?? false
        let holdCommandShiftToHighlight = try c.decodeIfPresent(Bool.self, forKey: .holdCommandShiftToHighlight) ?? true
        let holdFnControlForArrow = try c.decodeIfPresent(Bool.self, forKey: .holdFnControlForArrow) ?? true
        let funPointer = try c.decodeIfPresent(FunPointerStyle.self, forKey: .funPointer) ?? .none
        let funPointerScale = try c.decodeIfPresent(CGFloat.self, forKey: .funPointerScale) ?? 1.0
        let showPointerStick = try c.decodeIfPresent(Bool.self, forKey: .showPointerStick) ?? true
        let showHaloWithFunPointer = try c.decodeIfPresent(Bool.self, forKey: .showHaloWithFunPointer) ?? false
        let customPointerEmoji = try c.decodeIfPresent(String.self, forKey: .customPointerEmoji) ?? "🦆"

        self.init(
            shape: shape,
            visualStyle: visualStyle,
            visibilityMode: visibilityMode,
            diameter: diameter,
            outlineThickness: outlineThickness,
            opacity: opacity,
            color: color,
            gradientEndColor: gradientEndColor,
            innerFillOpacity: innerFillOpacity,
            glowRadius: glowRadius,
            contrastRim: contrastRim,
            idleHideDelay: idleHideDelay,
            primaryClickColor: primaryClickColor,
            secondaryClickColor: secondaryClickColor,
            animateClickFeedback: animateClickFeedback,
            useStationaryClickIndicator: useStationaryClickIndicator,
            holdCommandShiftToHighlight: holdCommandShiftToHighlight,
            holdFnControlForArrow: holdFnControlForArrow,
            funPointer: funPointer,
            funPointerScale: funPointerScale,
            showPointerStick: showPointerStick,
            showHaloWithFunPointer: showHaloWithFunPointer,
            customPointerEmoji: customPointerEmoji
        )
    }

    public static func clampDiameter(_ value: CGFloat) -> CGFloat {
        min(max(value, minDiameter), maxDiameter)
    }

    public static func clampOutlineThickness(_ value: CGFloat) -> CGFloat {
        min(max(value, minOutlineThickness), maxOutlineThickness)
    }

    public static func clampFunPointerScale(_ value: CGFloat) -> CGFloat {
        min(max(value, minFunPointerScale), maxFunPointerScale)
    }
}

public struct SpotlightSettings: Codable, Equatable, Sendable {
    public static let minDiameter: CGFloat = 80
    public static let maxDiameter: CGFloat = 720
    public static let resizeStep: CGFloat = 24

    public var shape: HaloShape
    public var diameter: CGFloat
    public var dimOpacity: Double
    public var dimAllDisplays: Bool
    public var borderThickness: CGFloat
    public var borderColor: RGBAColor
    public var featherRadius: CGFloat

    public init(
        shape: HaloShape = .circle,
        diameter: CGFloat = 220,
        dimOpacity: Double = 0.65,
        dimAllDisplays: Bool = true,
        borderThickness: CGFloat = 1.5,
        borderColor: RGBAColor = .white.withAlpha(0.55),
        featherRadius: CGFloat = 18
    ) {
        self.shape = shape
        self.diameter = Self.clampDiameter(diameter)
        self.dimOpacity = min(max(dimOpacity, 0.15), 0.92)
        self.dimAllDisplays = dimAllDisplays
        self.borderThickness = min(max(borderThickness, 0), 10)
        self.borderColor = borderColor
        self.featherRadius = min(max(featherRadius, 0), 48)
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let shape = try c.decodeIfPresent(HaloShape.self, forKey: .shape) ?? .circle
        let diameter = try c.decodeIfPresent(CGFloat.self, forKey: .diameter) ?? 220
        let dimOpacity = try c.decodeIfPresent(Double.self, forKey: .dimOpacity) ?? 0.65
        let dimAllDisplays = try c.decodeIfPresent(Bool.self, forKey: .dimAllDisplays) ?? true
        let borderThickness = try c.decodeIfPresent(CGFloat.self, forKey: .borderThickness) ?? 1.5
        let borderColor = try c.decodeIfPresent(RGBAColor.self, forKey: .borderColor) ?? .white.withAlpha(0.55)
        let featherRadius = try c.decodeIfPresent(CGFloat.self, forKey: .featherRadius) ?? 18
        self.init(
            shape: shape,
            diameter: diameter,
            dimOpacity: dimOpacity,
            dimAllDisplays: dimAllDisplays,
            borderThickness: borderThickness,
            borderColor: borderColor,
            featherRadius: featherRadius
        )
    }

    public static func clampDiameter(_ value: CGFloat) -> CGFloat {
        min(max(value, minDiameter), maxDiameter)
    }
}

public enum MagnificationMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case lens
    case fullScreen

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .lens: return "Pointer Lens"
        case .fullScreen: return "Full-Screen Zoom"
        }
    }
}

public enum MagnifierLensShape: String, Codable, CaseIterable, Identifiable, Sendable {
    case circle
    case roundedSquare

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .circle: return "Circle"
        case .roundedSquare: return "Rounded Square"
        }
    }
}

public struct MagnificationSettings: Codable, Equatable, Sendable {
    public static let minLensDiameter: CGFloat = 120
    public static let maxLensDiameter: CGFloat = 560
    public static let lensResizeStep: CGFloat = 24
    public static let minZoomFactor: CGFloat = 1.5
    public static let maxZoomFactor: CGFloat = 6.0
    public static let zoomStep: CGFloat = 0.5

    public var mode: MagnificationMode
    public var lensShape: MagnifierLensShape
    public var lensDiameter: CGFloat
    public var zoomFactor: CGFloat
    public var borderThickness: CGFloat
    public var borderColor: RGBAColor
    public var dimSurrounding: Bool
    public var surroundingDimOpacity: Double

    public init(
        mode: MagnificationMode = .lens,
        lensShape: MagnifierLensShape = .circle,
        lensDiameter: CGFloat = 240,
        zoomFactor: CGFloat = 2.0,
        borderThickness: CGFloat = 3,
        borderColor: RGBAColor = .white,
        dimSurrounding: Bool = false,
        surroundingDimOpacity: Double = 0.45
    ) {
        self.mode = mode
        self.lensShape = lensShape
        self.lensDiameter = Self.clampLensDiameter(lensDiameter)
        self.zoomFactor = Self.clampZoomFactor(zoomFactor)
        self.borderThickness = min(max(borderThickness, 0), 12)
        self.borderColor = borderColor
        self.dimSurrounding = dimSurrounding
        self.surroundingDimOpacity = min(max(surroundingDimOpacity, 0.1), 0.85)
    }

    public static func clampLensDiameter(_ value: CGFloat) -> CGFloat {
        min(max(value, minLensDiameter), maxLensDiameter)
    }

    public static func clampZoomFactor(_ value: CGFloat) -> CGFloat {
        min(max(value, minZoomFactor), maxZoomFactor)
    }
}

public enum AnnotationTool: String, Codable, CaseIterable, Identifiable, Sendable {
    case select
    case pen
    case highlighter
    case arrow
    case rectangle
    case ellipse
    case text

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .select: return "Select"
        case .pen: return "Pen"
        case .highlighter: return "Highlighter"
        case .arrow: return "Arrow"
        case .rectangle: return "Rectangle"
        case .ellipse: return "Ellipse"
        case .text: return "Text"
        }
    }

    public var shortcutHint: String {
        switch self {
        case .select: return "V"
        case .pen: return "P"
        case .highlighter: return "H"
        case .arrow: return "A"
        case .rectangle: return "R"
        case .ellipse: return "O"
        case .text: return "T"
        }
    }
}

public enum TrackpadDrawMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case cursorGlide
    case tabletSurface

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .cursorGlide: return "Glide at Cursor"
        case .tabletSurface: return "Trackpad Tablet"
        }
    }

    public var subtitle: String {
        switch self {
        case .cursorGlide: return "Touch lightly with 1 finger to ink at cursor; hold Space to move without drawing"
        case .tabletSurface: return "Map trackpad 1:1 to a focused portion of the screen; hold Space to reposition the pad"
        }
    }
}

public struct AnnotationSettings: Codable, Equatable, Sendable {
    public static let minLineWidth: CGFloat = 2
    public static let maxLineWidth: CGFloat = 28

    public var activeTool: AnnotationTool
    public var favoriteColors: [RGBAColor]
    public var selectedColorIndex: Int
    public var useRandomGradient: Bool
    public var lineWidth: CGFloat
    public var highlighterOpacity: Double
    public var textFontName: String
    public var textFontSize: CGFloat
    public var showTextPlaceholder: Bool
    public var autoEraseEnabled: Bool
    public var autoEraseDelay: TimeInterval
    public var retainAcrossSessions: Bool
    public var interactiveMode: Bool
    public var capsLockToggleEnabled: Bool
    public var whiteboardColor: RGBAColor
    public var startWithControlsHidden: Bool
    public var showCurrentToolIndicator: Bool
    public var touchDrawEnabled: Bool
    public var trackpadDrawMode: TrackpadDrawMode
    public var tabletRegionScale: Double

    public init(
        activeTool: AnnotationTool = .pen,
        favoriteColors: [RGBAColor] = [.coral, .amber, .emerald, .sky, .violet],
        selectedColorIndex: Int = 0,
        useRandomGradient: Bool = false,
        lineWidth: CGFloat = 5,
        highlighterOpacity: Double = 0.35,
        textFontName: String = "Helvetica Neue",
        textFontSize: CGFloat = 28,
        showTextPlaceholder: Bool = true,
        autoEraseEnabled: Bool = false,
        autoEraseDelay: TimeInterval = 3.0,
        retainAcrossSessions: Bool = false,
        interactiveMode: Bool = false,
        capsLockToggleEnabled: Bool = false,
        whiteboardColor: RGBAColor = .paper,
        startWithControlsHidden: Bool = false,
        showCurrentToolIndicator: Bool = true,
        touchDrawEnabled: Bool = true,
        trackpadDrawMode: TrackpadDrawMode = .cursorGlide,
        tabletRegionScale: Double = 0.45
    ) {
        self.activeTool = activeTool
        self.favoriteColors = favoriteColors.isEmpty ? [.coral, .amber, .emerald, .sky, .violet] : Array(favoriteColors.prefix(5))
        while self.favoriteColors.count < 5 {
            self.favoriteColors.append(.coral)
        }
        self.selectedColorIndex = min(max(selectedColorIndex, 0), 4)
        self.useRandomGradient = useRandomGradient
        self.lineWidth = Self.clampLineWidth(lineWidth)
        self.highlighterOpacity = min(max(highlighterOpacity, 0.15), 0.7)
        self.textFontName = textFontName
        self.textFontSize = min(max(textFontSize, 12), 120)
        self.showTextPlaceholder = showTextPlaceholder
        self.autoEraseEnabled = autoEraseEnabled
        self.autoEraseDelay = min(max(autoEraseDelay, 0.5), 30.0)
        self.retainAcrossSessions = retainAcrossSessions
        self.interactiveMode = interactiveMode
        self.capsLockToggleEnabled = capsLockToggleEnabled
        self.whiteboardColor = whiteboardColor
        self.startWithControlsHidden = startWithControlsHidden
        self.showCurrentToolIndicator = showCurrentToolIndicator
        self.touchDrawEnabled = touchDrawEnabled
        self.trackpadDrawMode = trackpadDrawMode
        self.tabletRegionScale = min(max(tabletRegionScale, 0.25), 0.85)
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            activeTool: try c.decodeIfPresent(AnnotationTool.self, forKey: .activeTool) ?? .pen,
            favoriteColors: try c.decodeIfPresent([RGBAColor].self, forKey: .favoriteColors) ?? [.coral, .amber, .emerald, .sky, .violet],
            selectedColorIndex: try c.decodeIfPresent(Int.self, forKey: .selectedColorIndex) ?? 0,
            useRandomGradient: try c.decodeIfPresent(Bool.self, forKey: .useRandomGradient) ?? false,
            lineWidth: try c.decodeIfPresent(CGFloat.self, forKey: .lineWidth) ?? 5,
            highlighterOpacity: try c.decodeIfPresent(Double.self, forKey: .highlighterOpacity) ?? 0.35,
            textFontName: try c.decodeIfPresent(String.self, forKey: .textFontName) ?? "Helvetica Neue",
            textFontSize: try c.decodeIfPresent(CGFloat.self, forKey: .textFontSize) ?? 28,
            showTextPlaceholder: try c.decodeIfPresent(Bool.self, forKey: .showTextPlaceholder) ?? true,
            autoEraseEnabled: try c.decodeIfPresent(Bool.self, forKey: .autoEraseEnabled) ?? false,
            autoEraseDelay: try c.decodeIfPresent(TimeInterval.self, forKey: .autoEraseDelay) ?? 3.0,
            retainAcrossSessions: try c.decodeIfPresent(Bool.self, forKey: .retainAcrossSessions) ?? false,
            interactiveMode: try c.decodeIfPresent(Bool.self, forKey: .interactiveMode) ?? false,
            capsLockToggleEnabled: try c.decodeIfPresent(Bool.self, forKey: .capsLockToggleEnabled) ?? false,
            whiteboardColor: try c.decodeIfPresent(RGBAColor.self, forKey: .whiteboardColor) ?? .paper,
            startWithControlsHidden: try c.decodeIfPresent(Bool.self, forKey: .startWithControlsHidden) ?? false,
            showCurrentToolIndicator: try c.decodeIfPresent(Bool.self, forKey: .showCurrentToolIndicator) ?? true,
            touchDrawEnabled: try c.decodeIfPresent(Bool.self, forKey: .touchDrawEnabled) ?? true,
            trackpadDrawMode: try c.decodeIfPresent(TrackpadDrawMode.self, forKey: .trackpadDrawMode) ?? .cursorGlide,
            tabletRegionScale: try c.decodeIfPresent(Double.self, forKey: .tabletRegionScale) ?? 0.45
        )
    }

    public var currentColor: RGBAColor {
        favoriteColors[min(max(selectedColorIndex, 0), favoriteColors.count - 1)]
    }

    public static func clampLineWidth(_ value: CGFloat) -> CGFloat {
        min(max(value, minLineWidth), maxLineWidth)
    }
}

public struct ShortcutSettings: Codable, Equatable, Sendable {
    public var bindings: [ShortcutAction: HotKeyBinding]

    public init(bindings: [ShortcutAction: HotKeyBinding] = Self.defaultBindings) {
        self.bindings = bindings
    }

    public static let defaultBindings: [ShortcutAction: HotKeyBinding] = [
        .toggleHighlighter: HotKeyBinding(keyCode: 4, modifiers: [.control, .option]), // ⌃⌥H
        .toggleSpotlight: HotKeyBinding(keyCode: 1, modifiers: [.control, .option]), // ⌃⌥S
        .toggleMagnification: HotKeyBinding(keyCode: 6, modifiers: [.control, .option]), // ⌃⌥Z
        .toggleAnnotation: HotKeyBinding(keyCode: 0, modifiers: [.control, .option]), // ⌃⌥A
        .toggleWhiteboard: HotKeyBinding(keyCode: 13, modifiers: [.control, .option]), // ⌃⌥W
        .captureScreenshot: HotKeyBinding(keyCode: 18, modifiers: [.control, .option, .shift]), // ⌃⌥⇧1
        .copyScreenshot: HotKeyBinding(keyCode: 8, modifiers: [.control, .option, .shift]), // ⌃⌥⇧C
        .increaseSize: HotKeyBinding(keyCode: 24, modifiers: [.control, .option]), // ⌃⌥=
        .decreaseSize: HotKeyBinding(keyCode: 27, modifiers: [.control, .option]), // ⌃⌥-
        .increaseZoom: HotKeyBinding(keyCode: 24, modifiers: [.control, .option, .shift]), // ⌃⌥⇧=
        .decreaseZoom: HotKeyBinding(keyCode: 27, modifiers: [.control, .option, .shift]), // ⌃⌥⇧-
    ]

    public func binding(for action: ShortcutAction) -> HotKeyBinding? {
        bindings[action]
    }

    public mutating func setBinding(_ binding: HotKeyBinding?, for action: ShortcutAction) {
        if let binding {
            bindings[action] = binding
        } else {
            bindings.removeValue(forKey: action)
        }
    }

    public func detectConflicts() -> [ShortcutConflict] {
        var grouped: [HotKeyBinding: [ShortcutAction]] = [:]
        for action in ShortcutAction.allCases {
            if let binding = bindings[action] {
                grouped[binding, default: []].append(action)
            }
        }
        return grouped
            .filter { $0.value.count > 1 }
            .map { ShortcutConflict(binding: $0.key, actions: $0.value) }
            .sorted { $0.binding.displayString < $1.binding.displayString }
    }
}

public struct AppPreferences: Codable, Equatable, Sendable {
    public var showMenuBarIcon: Bool
    public var showDockIcon: Bool
    public var screenshotFolderBookmark: Data?
    public var screenshotFolderDisplayPath: String?

    public init(
        showMenuBarIcon: Bool = true,
        showDockIcon: Bool = false,
        screenshotFolderBookmark: Data? = nil,
        screenshotFolderDisplayPath: String? = nil
    ) {
        self.showMenuBarIcon = showMenuBarIcon || !showDockIcon
        self.showDockIcon = showDockIcon
        self.screenshotFolderBookmark = screenshotFolderBookmark
        self.screenshotFolderDisplayPath = screenshotFolderDisplayPath
    }
}

public struct AppSettings: Codable, Equatable, Sendable {
    public static let schemaVersion = 1

    public var version: Int
    public var halo: HaloSettings
    public var spotlight: SpotlightSettings
    public var magnification: MagnificationSettings
    public var annotation: AnnotationSettings
    public var shortcuts: ShortcutSettings
    public var preferences: AppPreferences

    public init(
        version: Int = Self.schemaVersion,
        halo: HaloSettings = HaloSettings(),
        spotlight: SpotlightSettings = SpotlightSettings(),
        magnification: MagnificationSettings = MagnificationSettings(),
        annotation: AnnotationSettings = AnnotationSettings(),
        shortcuts: ShortcutSettings = ShortcutSettings(),
        preferences: AppPreferences = AppPreferences()
    ) {
        self.version = version
        self.halo = halo
        self.spotlight = spotlight
        self.magnification = magnification
        self.annotation = annotation
        self.shortcuts = shortcuts
        self.preferences = preferences
    }

    public static let `default` = AppSettings()
}
