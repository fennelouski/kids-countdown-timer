import XCTest

final class DuoLayoutTests: XCTestCase {
    func testFlatPlaybackKeepsEntireWindowAndPreviewNeedsSpace() throws {
        for size in [CGSize(width: 360, height: 500), CGSize(width: 700, height: 330)] {
            XCTAssertNil(DuoPanes(size: size, division: nil, expand: false))
            XCTAssertNil(DuoPanes(size: size, division: nil, expand: true))
        }
        for size in [CGSize(width: 820, height: 620), CGSize(width: 540, height: 810)] {
            XCTAssertNil(DuoPanes(size: size, division: nil, expand: false))
            let panes = try XCTUnwrap(DuoPanes(size: size, division: nil, expand: true))
            XCTAssertEqual(panes.scene.union(panes.desk), CGRect(origin: .zero, size: size))
        }
    }

    func testActiveFoldAvoidsHingeAndUsesBothPanes() throws {
        let size = CGSize(width: 760, height: 620)
        let bounds = CGRect(origin: .zero, size: size)
        for gap in [CGRect(x: 320, y: -15, width: 44, height: 710),
                    CGRect(x: -10, y: 280, width: 800, height: 30)] {
            for expand in [true, false] {
                let panes = try XCTUnwrap(DuoPanes(size: size, division: gap, expand: expand))
                XCTAssertEqual(panes.scene.union(panes.desk), bounds)
                XCTAssertFalse(panes.scene.intersects(panes.desk))
                XCTAssertFalse(panes.scene.intersects(gap))
                XCTAssertFalse(panes.desk.intersects(gap))
            }
        }
    }

    func testOneSidedWindowIgnoresOffscreenHinge() {
        let gap = CGRect(x: 390, y: 0, width: 34, height: 680)
        XCTAssertNil(DuoPanes(size: CGSize(width: 355, height: 680), division: gap, expand: false))
    }
}
