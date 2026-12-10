import Foundation

// The sensor axes map: the presets, the signed permutation, and the Pro 2's measured layout.

func imuAxisMapChecks() {
    let v = SIMD3<Double>(1, 2, 3)
    check(ImuAxisMap.aura.apply(v) == v, "the Aura's axes keep x, y and z")
    check(ImuAxisMap.one.apply(v) == SIMD3<Double>(1, -2, -3), "the One's axes flip y and z")
    check(ImuAxisMap.viturePro2.apply(v) == SIMD3<Double>(-1, 3, 2), "the Pro 2's axes turn sensor y to back and sensor z to up")
    check(ImuAxisMap.aura.label == "x right, y up, z back", "the Aura's layout is named")
    check(ImuAxisMap.one.label == "x right, y down, z front", "the One's layout is named")
    check(ImuAxisMap.viturePro2.label == "x left, y back, z up", "the Pro 2's layout is named")
    check(ImuAxisMap.one.detail == "right <- x, up <- -y, back <- -z", "the exact map is written for the log")
    check(ImuAxisMap.aura.isRotation && ImuAxisMap.one.isRotation && ImuAxisMap.viturePro2.isRotation,
          "the presets are real rotations, not mirrors")

    let json = (try? JSONEncoder().encode(ImuAxisMap.one)) ?? Data()
    check(String(decoding: json, as: UTF8.self).contains("\"y\":\"-y\""), "a source is saved as a short string")
    check((try? JSONDecoder().decode(ImuAxisMap.self, from: json)) == .one, "an axis map round trips")

    // A sensor axis already used by another app axis is swapped, never duplicated.
    var map = ImuAxisMap.aura
    map.set(ImuAxisMap.Source(.y, inverted: true), for: .x)
    check(map.x == ImuAxisMap.Source(.y, inverted: true), "the chosen source goes on its app axis")
    check(map.y == ImuAxisMap.Source(.x), "the old source moves to the other app axis")
    check(map.z == ImuAxisMap.Source(.z), "the third axis is left alone")
    check(map.isPermutation, "a swap keeps a signed permutation")
    check(map.isRotation, "a swap of two axes stays a rotation")

    var inverted = ImuAxisMap.aura
    inverted.set(ImuAxisMap.Source(.x, inverted: true), for: .x)
    check(inverted.x == ImuAxisMap.Source(.x, inverted: true), "the chosen sign is kept")
    check(inverted.y == ImuAxisMap.Source(.y, inverted: true), "the next axis flips its sign with it")
    check(inverted.apply(SIMD3<Double>(2, 3, 4)) == SIMD3<Double>(-2, -3, 4), "a sign change flips a second sign")
    check(inverted.isRotation, "a sign change keeps a real rotation")

    var mirror = ImuAxisMap.aura
    mirror.y = ImuAxisMap.Source(.y, inverted: true)
    check(!mirror.isRotation, "a single sign flip is a mirror")
    check(mirror.rotationNormalized.isRotation, "a mirror is normalized to a rotation")

    var duplicate = ImuAxisMap.aura
    duplicate.y = ImuAxisMap.Source(.x)
    check(!duplicate.isPermutation, "two app axes on one sensor axis are not a permutation")
    check(!duplicate.isRotation, "a duplicate is not a rotation")
    check(ImuAxisMap.Source.all.count == 6, "each row offers six signed choices")
    check(ImuAxisMap.Source(.z, inverted: true).label == "-Z", "a source has a short label")
}
