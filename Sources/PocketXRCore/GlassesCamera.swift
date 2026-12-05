import Foundation

// Which of the Mac's cameras is a pair of glasses' camera, from what macOS says about it: its name, and its model,
// which for a USB camera reads like "UVC Camera VendorID_13080 ProductID_1082" (USB ids in decimal). Kept apart from
// AVFoundation so the checks can run it.

public enum GlassesCamera {
    /// The names a pair of glasses' camera goes by.
    public static let names: [String] = ["xreal", "aura", "viture", "rokid"]

    /// The glasses makers' USB vendor numbers: XREAL 0x3318, VITURE 0x35CA. The XREAL Aura's camera is listed by
    /// macOS as plain "UVC Camera 0" (seen 16 Nov 2026), so its name alone does not find it.
    public static let vendors: [Int] = [0x3318, 0x35CA]

    /// VITURE's cameras carry the camera maker's vendor number (Sonix, 0x0C45), not VITURE's, so they are known by
    /// vendor and product together, as VITURE's own SDK knows them (viture_camera_provider.h, SDK 2.4.3): the Luma
    /// Pro, Luma Cyber and Luma Ultra 0C45:636B, the Beast 0C45:6368. A Luma Ultra's camera was listed beside its
    /// glasses (35CA:1104) in a user's glasses report (issue #21, 25 Nov 2026) and was not taken for the glasses'.
    public static let vitureCameras: [(vendor: Int, product: Int)] = [(0x0C45, 0x636B), (0x0C45, 0x6368)]

    /// The USB vendor and product numbers in a camera's model, nil for a camera whose model has none.
    public static func usbIds(model: String) -> (vendor: Int, product: Int)? {
        let lower: String = model.lowercased()
        guard let vendor = number(after: "vendorid_", in: lower), let product = number(after: "productid_", in: lower) else {
            return nil
        }
        return (vendor, product)
    }

    /// Whether a camera is a pair of glasses' camera: a glasses name, a glasses maker's vendor number, or one of
    /// VITURE's cameras by its USB ids. Such a camera faces away from the person, so its picture is never mirrored.
    public static func isGlasses(name: String, model: String) -> Bool {
        let lowerName: String = name.lowercased()
        if names.contains(where: { lowerName.contains($0) }) { return true }
        guard let ids = usbIds(model: model) else { return false }
        if vendors.contains(ids.vendor) { return true }
        return vitureCameras.contains { $0.vendor == ids.vendor && $0.product == ids.product }
    }

    /// Whether a glasses camera is XREAL's (its width of view is the Aura's, measured on Android).
    public static func isXreal(name: String, model: String) -> Bool {
        let lowerName: String = name.lowercased()
        if lowerName.contains("xreal") || lowerName.contains("aura") { return true }
        return usbIds(model: model)?.vendor == 0x3318
    }

    private static func number(after key: String, in text: String) -> Int? {
        guard let range = text.range(of: key) else { return nil }
        let digits = text[range.upperBound...].prefix(while: { $0.isNumber })
        return digits.isEmpty ? nil : Int(digits)
    }
}
