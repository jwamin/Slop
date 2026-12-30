import Testing

@testable import FullMetal

struct FixedStepAccumulatorTests {
  private let tick = 1.0 / 60.0

  @Test func wholeFramesGiveWholeTicks() {
    var accumulator = FixedStepAccumulator(step: tick, maximumSteps: 5)
    for _ in 0..<600 {
      #expect(accumulator.advance(by: tick) == 1)
    }
  }

  @Test func shortFramesAddUp() {
    var accumulator = FixedStepAccumulator(step: tick, maximumSteps: 5)
    #expect(accumulator.advance(by: tick / 2) == 0)
    #expect(abs(accumulator.alpha - 0.5) < 0.001)
    #expect(accumulator.advance(by: tick / 2) == 1)
    #expect(accumulator.alpha < 0.001)
  }

  @Test func aLongStallIsCappedAndDropped() {
    var accumulator = FixedStepAccumulator(step: tick, maximumSteps: 5)
    #expect(accumulator.advance(by: 2.5 * 1) == 5)
    #expect(accumulator.alpha <= 1)
    #expect(accumulator.advance(by: tick) <= 2)
  }

  @Test func negativeTimeIsIgnored() {
    var accumulator = FixedStepAccumulator(step: tick, maximumSteps: 5)
    #expect(accumulator.advance(by: -1) == 0)
    #expect(accumulator.alpha == 0)
  }
}
