import CoreGraphics
import Foundation

public struct RGBAColor: Codable, Equatable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double
    public var alpha: Double

    public init(red: Double, green: Double, blue: Double, alpha: Double = 1.0) {
        self.red = min(max(red, 0.0), 1.0)
        self.green = min(max(green, 0.0), 1.0)
        self.blue = min(max(blue, 0.0), 1.0)
        self.alpha = min(max(alpha, 0.0), 1.0)
    }

    public var cgColor: CGColor {
        CGColor(red: red, green: green, blue: blue, alpha: alpha)
    }

    public func withAlpha(_ newAlpha: Double) -> RGBAColor {
        RGBAColor(red: red, green: green, blue: blue, alpha: newAlpha)
    }

    public static let coral = RGBAColor(red: 0.98, green: 0.36, blue: 0.28)
    public static let amber = RGBAColor(red: 1.0, green: 0.72, blue: 0.14)
    public static let sky = RGBAColor(red: 0.16, green: 0.62, blue: 0.98)
    public static let emerald = RGBAColor(red: 0.16, green: 0.78, blue: 0.48)
    public static let violet = RGBAColor(red: 0.62, green: 0.38, blue: 0.98)
    public static let magenta = RGBAColor(red: 0.95, green: 0.24, blue: 0.64)
    public static let white = RGBAColor(red: 1.0, green: 1.0, blue: 1.0)
    public static let charcoal = RGBAColor(red: 0.11, green: 0.12, blue: 0.14)
    public static let paper = RGBAColor(red: 0.98, green: 0.98, blue: 0.97)
}
