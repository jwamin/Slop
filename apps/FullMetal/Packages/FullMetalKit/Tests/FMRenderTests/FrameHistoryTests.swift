import FMCore
import Testing
import simd

@testable import FMRender

struct FrameHistoryTests {
  private let parts = TestScene.makeWorld().scene.models

  private func advance(_ history: inout FrameHistory, _ frame: RenderFrame) -> FrameHistory.Step {
    history.advance(frame, parts: parts, aspectRatio: 16 / 9)
  }

  @Test func firstFrameHasNoHistory() {
    var history = FrameHistory()
    let step = advance(&history, TestScene.makeFrame(time: 5))
    #expect(step.isReset)
    #expect(step.deltaTime == 0)
    #expect(step.previousViewProjection == step.viewProjection)
    #expect(step.instances.allSatisfy { $0.previousModel == $0.model })
  }

  @Test func movingThingsKeepTheirPreviousTransform() {
    var history = FrameHistory()
    let first = advance(&history, TestScene.makeFrame(time: 1))
    let second = advance(
      &history,
      TestScene.makeFrame(yaw: 0.1, snapshot: TestScene.makeSnapshot(enemyX: 2.2), time: 1.5))
    #expect(!second.isReset)
    #expect(second.deltaTime == 0.5)
    #expect(second.previousViewProjection == first.viewProjection)
    #expect(second.instances[0].previousModel == first.instances[0].model)
    #expect(second.instances[0].model != first.instances[0].model)
  }

  @Test func weaponKeepsStillOnScreenWhenTheCameraMoves() {
    var history = FrameHistory()
    let first = advance(&history, TestScene.makeFrame())
    let second = advance(
      &history, TestScene.makeFrame(yaw: 0.3, pitch: 0.1, position: SIMD3(1, 2, 3)))
    let weapon = second.instances.count - 1
    let now = second.view * second.instances[weapon].model
    let before = first.view * second.instances[weapon].previousModel
    for column in 0..<4 {
      #expect(simd_distance(now[column], before[column]) < 1e-5)
    }
  }

  @Test func newEpochDropsHistory() {
    var history = FrameHistory()
    _ = advance(&history, TestScene.makeFrame())
    let step = advance(
      &history,
      TestScene.makeFrame(yaw: 1, snapshot: TestScene.makeSnapshot(enemyX: 4, epoch: 2), time: 3))
    #expect(step.isReset)
    #expect(step.deltaTime == 0)
    #expect(step.previousViewProjection == step.viewProjection)
    #expect(step.instances[0].previousModel == step.instances[0].model)
  }
}
