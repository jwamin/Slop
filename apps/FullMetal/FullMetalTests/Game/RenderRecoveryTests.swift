import Testing

@testable import FullMetal

struct RebuildBudgetTests {
  @Test func errorsCloseTogetherUseUpTheAllowance() {
    var budget = RebuildBudget()
    for _ in 0..<RebuildBudget.maximum {
      let isAllowed = budget.spend()
      #expect(isAllowed)
      budget.frameDrawn()
    }
    let isAllowedAgain = budget.spend()
    #expect(!isAllowedAgain)
  }

  @Test func aLongRunOfGoodFramesRestoresIt() {
    var budget = RebuildBudget()
    for _ in 0..<RebuildBudget.maximum {
      let isAllowed = budget.spend()
      #expect(isAllowed)
    }
    for _ in 0..<RebuildBudget.goodFramesToRecover - 1 {
      budget.frameDrawn()
    }
    #expect(budget.used == RebuildBudget.maximum)
    budget.frameDrawn()
    #expect(budget.used == 0)
    let isAllowed = budget.spend()
    #expect(isAllowed)
  }
}

@MainActor
struct GameModelTests {
  @Test func visibilityIsKeptUntilThereIsSomethingToApplyItTo() {
    let model = GameModel()
    model.setActive(false, isVisible: false)
    #expect(!model.isVisible)
    #if os(macOS)
      #expect(!model.isDrawingPaused)
    #else
      #expect(model.isDrawingPaused)
    #endif
  }

  @Test func aRenderingFailureShowsTheUnsupportedScreen() {
    let model = GameModel()
    model.renderingFailed()
    guard case .unsupported = model.status else {
      Issue.record("expected the unsupported screen")
      return
    }
  }
}
