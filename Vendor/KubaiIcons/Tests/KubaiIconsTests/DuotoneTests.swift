import XCTest
@testable import KubaiIcons

final class DuotoneTests: XCTestCase {
    func testEveryIconHasMotionAndReturnsToRest() throws {
        XCTAssertEqual(DuoCatalog.icons.count, KubaiDuotoneName.allCases.count)
        for name in KubaiDuotoneName.allCases {
            let id = name.rawValue
            let icon = try XCTUnwrap(DuoCatalog.icon(id), id)
            XCTAssertFalse(icon.layers.isEmpty, id)
            XCTAssertFalse(icon.moves.isEmpty, id)
            XCTAssertTrue(Set(icon.moves.keys).isSubset(of: Set(icon.layers.map(\.id) + ["all"])), id)
            var motion = DuoMotion(icon)
            let rest = motion.poses(icon, at: 0)
            motion.set(true, icon: icon, at: 0)
            let frames = (1...20).map { motion.poses(icon, at: icon.duration * Double($0) / 20) }
            XCTAssertTrue(frames.contains { $0 != rest }, id)
            XCTAssertFalse(motion.isRunning(icon, at: icon.duration), id)
            motion.set(false, icon: icon, at: icon.duration)
            let end = icon.duration + DuoTiming.back
            for (layer, pose) in motion.poses(icon, at: end) {
                for (key, value) in pose {
                    let original = try XCTUnwrap(rest[layer]?[key])
                    XCTAssertEqual(value, original, accuracy: 0.00001, id)
                }
            }
            XCTAssertFalse(motion.isRunning(icon, at: end), id)
        }
    }

    func testReducedMotionAndInterruptedHover() throws {
        let icon = try XCTUnwrap(DuoCatalog.icon("settings"))
        var motion = DuoMotion(icon)
        motion.set(true, icon: icon, at: 0)
        let midway = motion.poses(icon, at: 130)
        motion.set(false, icon: icon, at: 130)
        XCTAssertEqual(motion.poses(icon, at: 130), midway)
        motion.set(true, icon: icon, at: 200, instant: true)
        XCTAssertFalse(motion.isRunning(icon, at: 200))
        XCTAssertEqual(motion.poses(icon, at: 200)["0"]?[.r], 180)
        motion.set(false, icon: icon, at: 201, instant: true)
        XCTAssertEqual(motion.poses(icon, at: 201)["0"]?[.r], 0)
    }
}
