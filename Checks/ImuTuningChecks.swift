import Foundation

// The motion sensor tuning: the gyro gain and how a model's tuning is saved and applied. The axis map itself is
// checked in ImuAxisMapChecks.

func imuTuningChecks() {
    tuningChecks()
    fusionGainChecks()
    tuningSettingsChecks()
    reportChecks()
}

private func tuningChecks() {
    var t = ImuTuning()
    check(t.axes == nil && t.yawSensitivity == 100 && t.gains == SIMD3<Double>(1, 1, 1), "the defaults keep the model's axes at 100%")

    t.yawSensitivity = 200
    check(t.gains == SIMD3<Double>(1, 2, 1), "yaw sensitivity scales yaw only")
    check(t.text == "200%", "yaw sensitivity is written for the log")

    var wild = ImuTuning(yawSensitivity: 0)
    wild = wild.clamped
    check(wild.yawSensitivity == 25, "yaw sensitivity is brought inside 25 to 300%")
    wild.yawSensitivity = .nan
    check(wild.clamped.yawSensitivity == 100, "NaN takes 100%")
    wild.yawSensitivity = 500
    check(wild.clamped.yawSensitivity == 300, "over 300% is 300")

    var duplicate = ImuTuning()
    duplicate.axes = ImuAxisMap(x: ImuAxisMap.Source(.x), y: ImuAxisMap.Source(.x), z: ImuAxisMap.Source(.z))
    check(duplicate.clamped.axes == nil, "a map that is not a permutation falls back to the model's axes")
    duplicate.axes = .one
    check(duplicate.clamped.axes == .one, "a valid map is kept")

    let mirror = ImuTuning(axes: ImuAxisMap(x: ImuAxisMap.Source(.x), y: ImuAxisMap.Source(.y, inverted: true),
                                           z: ImuAxisMap.Source(.z)))
    check(mirror.clamped.axes?.isRotation == true, "a mirrored map is normalized to a rotation")

    let custom = ImuTuning(axes: .one, yawSensitivity: 150)
    check(custom.logLine.contains("custom") && custom.logLine.contains("yaw sensitivity 150%"),
          "the log line says the map and yaw sensitivity")
}

private func fusionGainChecks() {
    let deg = Double.pi / 180
    let level = SIMD3<Double>(0, 9.81, 0)
    var ns: UInt64 = 0

    func feed(_ fusion: HeadFusion, seconds: Double, gyro: SIMD3<Double>, accel: SIMD3<Double>, hz: Double = 1000) {
        let n = Int(seconds * hz)
        for _ in 0..<n {
            fusion.report(ImuSample(timestampNs: ns, gyro: gyro, accel: accel), arrived: Double(ns) / 1e9)
            ns += UInt64(1e9 / hz)
        }
    }

    // 100%: a 30 degree a second yaw for one second turns the view 30 degrees.
    let plain = HeadFusion(axes: .aura)
    feed(plain, seconds: 4, gyro: .zero, accel: level)
    feed(plain, seconds: 1, gyro: SIMD3<Double>(0, 30 * deg, 0), accel: level)
    let plainYaw = plain.view().yaw / deg
    check(abs(plainYaw - 30) < 2, "100% turns a 30 degree head turn into a 30 degree view turn: \(plainYaw)")

    // 200% on yaw: the same turn moves the view twice as far.
    let doubled = HeadFusion(axes: .aura, gain: SIMD3<Double>(1, 2, 1))
    feed(doubled, seconds: 4, gyro: .zero, accel: level)
    feed(doubled, seconds: 1, gyro: SIMD3<Double>(0, 30 * deg, 0), accel: level)
    let doubledYaw = doubled.view().yaw / deg
    check(abs(doubledYaw - 60) < 3, "200% turns the same head turn into 60 degrees: \(doubledYaw)")

    // The gain can change while the fusion runs: the bias is not learnt again and the turn keeps adding.
    let live = HeadFusion(axes: .aura)
    feed(live, seconds: 4, gyro: .zero, accel: level)
    feed(live, seconds: 1, gyro: SIMD3<Double>(0, 30 * deg, 0), accel: level)
    live.setRateGain(SIMD3<Double>(1, 0.5, 1))
    feed(live, seconds: 1, gyro: SIMD3<Double>(0, 30 * deg, 0), accel: level)
    let liveYaw = live.view().yaw / deg
    check(abs(liveYaw - 45) < 3, "a live gain change adds half of the next turn: \(liveYaw)")

    // The One's sensor sends y down. Its mapped samples read level, and a positive sensor y is a turn to the right.
    let one = HeadFusion(axes: .one)
    feed(one, seconds: 4, gyro: .zero, accel: SIMD3<Double>(0, -9.81, 0))
    feed(one, seconds: 1, gyro: SIMD3<Double>(0, 30 * deg, 0), accel: SIMD3<Double>(0, -9.81, 0))
    let oneYaw = one.view().yaw / deg
    check(abs(oneYaw + 30) < 2, "the One's mapped axes turn a positive sensor yaw right: \(oneYaw)")
}

private func tuningSettingsChecks() {
    let older = try? JSONDecoder().decode(SpaceSettings.self, from: Data(#"{"screens": 3}"#.utf8))
    check(older?.imuTunings.isEmpty == true, "an older settings file has no motion sensor tuning")
    check(older?.imuSettingsShown == false, "an older settings file hides the sensor settings")
    check(!SpaceSettings().imuSettingsShown, "sensor settings are hidden by default")

    var shown = SpaceSettings()
    shown.imuSettingsShown = true
    let shownBack = try? JSONDecoder().decode(SpaceSettings.self, from: JSONEncoder().encode(shown))
    check(shownBack?.imuSettingsShown == true, "showing the sensor settings round trips")

    var s = SpaceSettings()
    let aura = ImuTuning(axes: .one, yawSensitivity: 150)
    s.setImuTuning(aura, for: "3318:0439")
    check(s.imuTuning(for: "3318:0439") == aura.clamped, "a model's tuning is kept under its USB key")
    check(s.imuTuning(for: "3318:0437") == ImuTuning(), "another model keeps the defaults")
    check(s.imuTunings.count == 1, "only the model that was changed is stored")

    let json = (try? JSONEncoder().encode(s)) ?? Data()
    let back = try? JSONDecoder().decode(SpaceSettings.self, from: json)
    check(back?.imuTuning(for: "3318:0439") == aura.clamped, "a model's tuning round trips")
    check(String(decoding: json, as: UTF8.self).contains("3318:0439"), "the USB key is the settings key")

    s.setImuTuning(ImuTuning(), for: "3318:0439")
    check(s.imuTunings.isEmpty, "resetting a model forgets its entry")

    var wild = ImuTuning()
    wild.yawSensitivity = 0
    let read = try? JSONDecoder().decode(SpaceSettings.self, from: Data(#"{"imuTunings":{"3318:0439":{"yawSensitivity":0}}}"#.utf8))
    check(read?.imuTuning(for: "3318:0439").clamped == wild.clamped, "a file's out-of-range values are clamped")
    let partial = try? JSONDecoder().decode(SpaceSettings.self, from: Data(#"{"imuTunings":{"3318:0439":{}}}"#.utf8))
    check(partial?.imuTuning(for: "3318:0439").yawSensitivity == 100, "a missing field takes its default")
}

private func reportChecks() {
    let aura = Glasses(name: "XREAL Aura", family: .aura, vendor: Glasses.xreal, product: 0x0439)
    check(aura.key == "3318:0439", "a model's settings key")
    let lines = GlassesReport.modelLines(aura)
    check(lines.contains { $0.contains("XREAL Aura") }, "the report names the model")
    check(lines.contains { $0.contains("x right, y up, z back") }, "the report names its automatic axes")

    let custom = ImuTuning(axes: .one, yawSensitivity: 150)
    let tuned = GlassesReport.modelLines(aura, tuning: custom)
    check(tuned.contains { $0.contains("(custom)") }, "the report marks a custom axis map")
    check(tuned.contains { $0.contains("Motion sensor tuning") }, "the report includes the tuning")
    check(tuned.contains { $0.contains("yaw sensitivity 150%") }, "the report includes the yaw sensitivity")

    // The Pro 2 keeps its measured map and can be tuned like the other models.
    let pro2 = Glasses(name: "VITURE Pro 2", family: .viture, vendor: Glasses.viture, product: Glasses.viturePro2)
    check(pro2.key == "35CA:1301", "the Pro 2's settings key")
    check(pro2.axes == .viturePro2, "the Pro 2 starts with x left, y back, z up")
    let pro2Lines = GlassesReport.modelLines(pro2)
    check(pro2Lines.contains { $0.contains("x left, y back, z up") }, "the report names the Pro 2's axes")
    let pro2Tuned = GlassesReport.modelLines(pro2, tuning: custom)
    check(pro2Tuned.contains { $0.contains("Motion sensor tuning") }, "the Pro 2 report includes the tuning")
}
