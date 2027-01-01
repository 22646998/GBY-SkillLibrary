import XCTest
@testable import KubaiIcons

final class LineTests: XCTestCase {
    func testToolbarOutlinesAndHover() throws {
        for name in KubaiLineName.allCases {
            let icon = try XCTUnwrap(LineCatalog.icon(name.rawValue))
            let scene = icon.scene(stroke: 1.5, variant: .outline)
            XCTAssertFalse(scene.items.isEmpty)
            XCTAssertFalse(scene.fill)
            let motion = LineMotion(icon, scene: scene)
            var player = LinePlayback()
            player.hover(true, motion: motion, at: 0, reduceMotion: true)
            XCTAssertFalse(player.isRunning(motion, at: 0))
            player.hover(true, motion: motion, at: 10, reduceMotion: false)
            let rest = motion.poses(at: nil)
            XCTAssertTrue((1...20).contains { frame in
                let t = player.time(motion, at: 10 + motion.span * Double(frame) / 20)
                return motion.poses(at: t) != rest
            }, name.rawValue)
            player.hover(false, motion: motion, at: 50, reduceMotion: false)
            XCTAssertNil(player.time(motion, at: 10 + motion.span * 2))
        }
    }
}
