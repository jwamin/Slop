import CoreGraphics
import Testing
import simd

@testable import FMCore

/// Finds inks that show a given colour, independently of `InkGamut`: a search over the four
/// ink amounts through the profile.
private func distanceFromInks(_ srgb: SIMD3<Float>) -> Float {
  let target = InkGamut.oklab(InkGamut.linear(srgb))
  func error(_ ink: SIMD4<Float>) -> Float {
    let color = InkColor(c: ink.x, m: ink.y, y: ink.z, k: ink.w)
    return simd_distance(InkGamut.oklab(color.linear), target)
  }
  var closest = Float.infinity
  let starts: [SIMD4<Float>] = [
    .zero, SIMD4(50, 50, 50, 0), SIMD4(50, 50, 50, 50), SIMD4(100, 0, 0, 0),
    SIMD4(0, 100, 100, 0), SIMD4(100, 0, 100, 0), SIMD4(100, 100, 0, 0),
    SIMD4(0, 0, 100, 0), SIMD4(70, 70, 70, 80), SIMD4(0, 100, 0, 0),
  ]
  for start in starts {
    var ink = start
    var best = error(ink)
    var step: Float = 20
    while step > 0.5, best > 0.004 {
      var moved = false
      // One or two inks at a time: along the edge of the range a single one cannot move.
      for first in 0..<4 {
        for second in first..<4 {
          for (a, b) in [(1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)]
          where second != first || b == 0 {
            var next = ink
            next[first] += Float(a) * step
            next[second] += Float(b) * step
            next = simd_clamp(next, .zero, SIMD4(repeating: 100))
            let value = error(next)
            if value < best - 1e-6 {
              (ink, best, moved) = (next, value, true)
            }
          }
        }
      }
      if !moved { step /= 2 }
    }
    closest = min(closest, best)
    if closest <= 0.004 { break }
  }
  return closest
}

@Suite struct InkTests {
  private static let table = InkTable()

  private func look(up srgb: SIMD3<Float>) -> SIMD3<Float> {
    Self.table.color(at: srgb)
  }

  /// Solids, overprints and the mixtures the game is made of.
  private let inks: [InkColor] = [
    InkColor(c: 0, m: 0, y: 0, k: 0), InkColor(c: 100, m: 0, y: 0, k: 0),
    InkColor(c: 0, m: 100, y: 0, k: 0), InkColor(c: 0, m: 0, y: 100, k: 0),
    InkColor(c: 0, m: 0, y: 0, k: 100), InkColor(c: 0, m: 100, y: 100, k: 0),
    InkColor(c: 100, m: 0, y: 100, k: 0), InkColor(c: 100, m: 100, y: 0, k: 0),
    InkColor(c: 100, m: 100, y: 100, k: 100), InkColor(c: 100, m: 90, y: 30, k: 55),
    InkColor(c: 0, m: 16, y: 100, k: 0), InkColor(c: 100, m: 55, y: 0, k: 0),
    InkColor(c: 55, m: 0, y: 42, k: 0), InkColor(c: 0, m: 3, y: 18, k: 0),
    InkColor(c: 61, m: 0, y: 100, k: 39),
  ]

  @Test func paperIsWhiteAndSolidInksAreSaturated() {
    #expect(simd_reduce_min(InkColor(c: 0, m: 0, y: 0, k: 0).srgb) > 0.99)
    let cyan = InkColor(c: 100, m: 0, y: 0, k: 0).srgb
    #expect(cyan.x < 0.05 && cyan.z > 0.8, "\(cyan)")
  }

  @Test func inkColorsPassThroughNearlyUnchanged() {
    for ink in inks {
      let input = ink.srgb
      let output = look(up: input)
      let change = simd_distance(
        InkGamut.oklab(InkGamut.linear(input)), InkGamut.oklab(InkGamut.linear(output)))
      #expect(change < 0.025, "\(ink): \(input * 255) became \(output * 255)")
    }
  }

  @Test func everyOutputIsWithinTheInkRange() {
    // The corners, edges and middle of sRGB, and points that fall between the entries.
    var inputs: [SIMD3<Float>] = []
    for red in stride(from: Float(0), through: 1, by: 0.2) {
      for green in stride(from: Float(0), through: 1, by: 0.2) {
        for blue in stride(from: Float(0), through: 1, by: 0.2) {
          inputs.append(SIMD3(red, green, blue))
        }
      }
    }
    var generator = SeededGenerator(seed: 4)
    for _ in 0..<200 {
      inputs.append(
        SIMD3(
          generator.float(in: 0...1), generator.float(in: 0...1), generator.float(in: 0...1)))
    }
    var worst = (distance: Float(0), input: SIMD3<Float>.zero)
    for input in inputs {
      let distance = distanceFromInks(look(up: input))
      if distance > worst.distance { worst = (distance, input) }
    }
    // About the smallest difference that can be seen between two patches.
    #expect(worst.distance < 0.025, "\(worst.input * 255) is \(worst.distance) outside")
    // The range is narrower than sRGB's, so this check can fail.
    #expect(distanceFromInks(SIMD3(0, 0, 1)) > 0.1)
    #expect(distanceFromInks(SIMD3(0, 1, 0)) > 0.1)
  }

  @Test func saturatedColorsStaySaturated() {
    // Far more colourful than a round trip through the profile, which gives (220, 76, 48)
    // for red and (148, 200, 131) for green.
    let floors: [(SIMD3<Float>, Float)] = [
      (SIMD3(1, 0, 0), 0.6), (SIMD3(0, 1, 0), 0.35), (SIMD3(0, 0, 1), 0.35),
      (SIMD3(1, 1, 0), 0.65),
      // The brightest cyans and magentas are far lighter than the solid inks.
      (SIMD3(0, 1, 1), 0.2), (SIMD3(1, 0, 1), 0.25),
    ]
    for (primary, floor) in floors {
      let output = look(up: primary)
      #expect(
        simd_reduce_max(output) - simd_reduce_min(output) > floor, "\(primary): \(output * 255)")
    }
  }

  @Test func greysStayNeutralOrderedAndSmooth() {
    var previous: Float = -1
    for level in 0...255 {
      let output = look(up: SIMD3(repeating: Float(level) / 255)) * 255
      // Paper white is a shade warm, which the entries beside white carry into it.
      #expect(simd_reduce_max(output) - simd_reduce_min(output) < 1.5, "\(level): \(output)")
      #expect(output.y > previous, "\(level)")
      #expect(previous < 0 || output.y - previous < 2, "\(level): a jump")
      previous = output.y
    }
  }

  @Test func neighbouringColorsStayNeighbours() {
    // Ramps through the edge of the range, one 8-bit step at a time: no banding jumps.
    let grey = SIMD3<Float>(repeating: 0.5)
    let ends: [SIMD3<Float>] = [
      SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1), SIMD3(1, 0, 1), SIMD3(0, 1, 1),
      SIMD3(1, 1, 0),
    ]
    for start in [grey, .zero] {
      for end in ends {
        var previous = look(up: start)
        var worst = (jump: Float(0), input: start)
        for step in 1...255 {
          let input = simd_mix(start, end, SIMD3(repeating: Float(step) / 255))
          let output = look(up: input)
          let jump = simd_reduce_max(simd_abs(output - previous)) * 255
          if jump > worst.jump { worst = (jump, input) }
          previous = output
        }
        #expect(worst.jump < 4, "\(start) to \(end) at \(worst.input * 255): \(worst.jump)")
      }
    }
  }
}
