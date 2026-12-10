import Foundation

/// The motion sensor tuning kept for one glasses model: a custom axis map and the gyro sensitivity.
///
/// Only yaw is scaled. Pitch and roll are kept at 100%: their true angle is held by gravity, so another gain would sag
/// back within a second. The map is a real rotation, never a mirror.
public struct ImuTuning: Codable, Equatable, Sendable {
    /// nil: the model's own map (`Glasses.axes`).
    public var axes: ImuAxisMap?
    /// Yaw sensitivity, percent: 100 keeps the glasses' own motion.
    public var yawSensitivity: Double

    public static let yawSensitivityRange = 25.0...300.0

    public init(axes: ImuAxisMap? = nil, yawSensitivity: Double = 100) {
        self.axes = axes
        self.yawSensitivity = yawSensitivity
    }

    /// The gain the fusion applies per head axis: yaw only, pitch and roll stay at 100%.
    public var gains: SIMD3<Double> {
        SIMD3(1, yawSensitivity / 100, 1)
    }

    public static func clampPercent(_ value: Double) -> Double {
        guard value.isFinite else { return 100 }
        return min(max(value, yawSensitivityRange.lowerBound), yawSensitivityRange.upperBound)
    }

    public var clamped: ImuTuning {
        var t = self
        t.yawSensitivity = Self.clampPercent(t.yawSensitivity)
        if let axes = t.axes, axes.isPermutation {
            t.axes = axes.rotationNormalized
        } else {
            t.axes = nil
        }
        return t
    }

    /// "100%" or "150%".
    public var text: String {
        "\(Int(yawSensitivity.rounded()))%"
    }

    /// One line for the log and the glasses report.
    public var logLine: String {
        "\(axes.map { "custom (\($0.detail))" } ?? "automatic"), yaw sensitivity \(text)"
    }

    private enum CodingKeys: String, CodingKey {
        case axes, yawSensitivity
    }

    // A missing field takes its default, so an older or hand-edited entry still reads.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        axes = try c.decodeIfPresent(ImuAxisMap.self, forKey: .axes)
        yawSensitivity = try c.decodeIfPresent(Double.self, forKey: .yawSensitivity) ?? 100
    }
}
