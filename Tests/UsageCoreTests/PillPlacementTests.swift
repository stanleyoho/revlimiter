import Testing
import CoreGraphics
@testable import UsageCore

@Suite struct PillPlacementTests {
    let main = CGRect(x: 0, y: 0, width: 1512, height: 982)          // full frame
    let mainVisible = CGRect(x: 0, y: 0, width: 1512, height: 949)   // below menu bar

    @Test func defaultIsTopRightWithMargin() {
        #expect(PillPlacement.defaultTopRight(mainVisibleFrame: mainVisible) == CGPoint(x: 1504, y: 941))
    }

    @Test func defaultUsesMaxEdgesNotSize() {
        let dockLeft = CGRect(x: 80, y: 0, width: 1432, height: 949)
        let dockBottom = CGRect(x: 0, y: 70, width: 1512, height: 879)
        #expect(PillPlacement.defaultTopRight(mainVisibleFrame: dockLeft) == CGPoint(x: 1504, y: 941))
        #expect(PillPlacement.defaultTopRight(mainVisibleFrame: dockBottom) == CGPoint(x: 1504, y: 941))
    }

    @Test func nilSavedUsesDefault() {
        #expect(PillPlacement.resolvedTopRight(saved: nil, mainVisibleFrame: mainVisible, screenFrames: [main])
                == CGPoint(x: 1504, y: 941))
    }

    @Test func savedOnScreenKept() {
        let p = CGPoint(x: 700, y: 400)
        #expect(PillPlacement.resolvedTopRight(saved: p, mainVisibleFrame: mainVisible, screenFrames: [main]) == p)
    }

    @Test func savedOverMenuBarKept() {
        let p = CGPoint(x: 1000, y: 970)
        #expect(PillPlacement.resolvedTopRight(saved: p, mainVisibleFrame: mainVisible, screenFrames: [main]) == p)
    }

    @Test func savedOnLeftSecondaryKept() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1080)
        let p = CGPoint(x: -100, y: 1000)
        #expect(PillPlacement.resolvedTopRight(saved: p, mainVisibleFrame: mainVisible, screenFrames: [main, left]) == p)
    }

    @Test func savedOnUnpluggedDisplayFallsBack() {
        #expect(PillPlacement.resolvedTopRight(saved: CGPoint(x: 3000, y: 500), mainVisibleFrame: mainVisible,
                                               screenFrames: [main]) == CGPoint(x: 1504, y: 941))
    }

    @Test func savedFlushTopRightEdgeKept() {
        for p in [CGPoint(x: 1512, y: 982), CGPoint(x: 1512, y: 500)] {
            #expect(PillPlacement.resolvedTopRight(saved: p, mainVisibleFrame: mainVisible, screenFrames: [main]) == p)
        }
    }

    @Test func nonFiniteSavedFallsBack() {
        #expect(PillPlacement.resolvedTopRight(saved: CGPoint(x: CGFloat.nan, y: CGFloat.nan), mainVisibleFrame: mainVisible,
                                               screenFrames: [main]) == CGPoint(x: 1504, y: 941))
    }

    @Test func frameKeepsTopRightWhenWidthGrows() {
        let tr = CGPoint(x: 1504, y: 941)
        let narrow = PillPlacement.frame(topRight: tr, size: CGSize(width: 90, height: 26))
        let wide = PillPlacement.frame(topRight: tr, size: CGSize(width: 180, height: 26))
        #expect(narrow == CGRect(x: 1414, y: 915, width: 90, height: 26))
        #expect(wide == CGRect(x: 1324, y: 915, width: 180, height: 26))
    }

    @Test func smallJitterIsClick() {
        #expect(PillPlacement.isClick(from: .zero, to: CGPoint(x: 2, y: 2)))
        #expect(!PillPlacement.isClick(from: .zero, to: CGPoint(x: 3, y: 0)))
        #expect(!PillPlacement.isClick(from: .zero, to: CGPoint(x: 40, y: -12)))
    }

    private static let screen = CGRect(x: 0, y: 0, width: 1512, height: 982)
    private static let pillSize = CGSize(width: 90, height: 26)

    @Test func clampKeepsInsidePoint() {
        #expect(PillPlacement.clampedTopRight(CGPoint(x: 700, y: 400), size: Self.pillSize, screen: Self.screen)
                == CGPoint(x: 700, y: 400))
    }

    @Test func clampPullsBackPastTopRight() {
        #expect(PillPlacement.clampedTopRight(CGPoint(x: 1600, y: 1000), size: Self.pillSize, screen: Self.screen)
                == CGPoint(x: 1512, y: 982))
    }

    @Test func clampPushesInPastBottomLeft() {
        #expect(PillPlacement.clampedTopRight(CGPoint(x: 10, y: 5), size: Self.pillSize, screen: Self.screen)
                == CGPoint(x: 90, y: 26))
    }
}
