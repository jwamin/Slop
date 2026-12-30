import FMCore
import Testing
import simd

@testable import FMSim

/// The grid may offer too much but must never leave out a collider that is in reach.
@Test func theColliderGridMissesNothing() {
  var random = SeededGenerator(seed: 11)
  func point() -> SIMD2<Float> {
    SIMD2(random.float(in: -30...30), random.float(in: -30...30))
  }
  let colliders = (0..<300).map { i in
    let p = point()
    let shape: Collider.Shape =
      i % 2 == 0
      ? .box(
        center: SIMD3(p.x, 1, p.y),
        halfExtents: SIMD3(random.float(in: 0.05...6), 1, random.float(in: 0.05...1)),
        yaw: random.float(in: 0...6.28))
      : .cylinder(base: SIMD3(p.x, 0, p.y), radius: random.float(in: 0.1...3), height: 2)
    return Collider(shape: shape, surface: .stone)
  }
  // Smaller than the spread of colliders, so that some lie outside it.
  let grid = ColliderGrid(colliders: colliders, origin: SIMD2(-24, -24), size: SIMD2(48, 48))
  func reaches(_ index: Int, _ a: SIMD2<Float>, _ b: SIMD2<Float>, margin: Float) -> Bool {
    (0...400).contains { step in
      let p = a + (b - a) * (Float(step) / 400)
      return CollisionWorld.separation(of: p, radius: margin, from: colliders[index]) != nil
    }
  }
  for i in 0..<100 {
    let a = point()
    let b = i % 4 == 0 ? SIMD2(a.x + 9, a.y) : point()
    var seen = Set<Int>()
    _ = grid.allSatisfy(along: a, b, margin: 0.4) {
      seen.insert($0)
      return true
    }
    let near = Set(grid.indices(near: a, margin: 1.4).map { Int($0) })
    for index in colliders.indices {
      if reaches(index, a, b, margin: 0.4) { #expect(seen.contains(index)) }
      if reaches(index, a, a, margin: 1.4) { #expect(near.contains(index)) }
    }
  }
}
