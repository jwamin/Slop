import FMCore
import Foundation

/// Generates every sound as mono samples. The same kind always gives the same samples.
enum SoundSynthesizer {
  static let sampleRate = 48_000.0
  static let surfDuration = 8.0

  static func samples(for kind: SoundKind) -> [Float] {
    var random = SeededGenerator(seed: 0x5EED)
    switch kind {
    case .shot:
      var crack = noise(0.28, using: &random)
      lowPass(&crack, cutoff: 5_000)
      decay(&crack, rate: 18)
      var thump = sweep(0.28, from: 160, to: 45)
      decay(&thump, rate: 14)
      return finish(mix(crack, thump), peak: 0.9)
    case .dryFire:
      return finish(click(0.06, frequency: 2_200, using: &random), peak: 0.35)
    case .reloadStart:
      let first = click(0.09, frequency: 900, using: &random)
      let second = click(0.09, frequency: 600, using: &random)
      return finish(sequence([first, silence(0.12), second]), peak: 0.45)
    case .reloadFinish:
      let first = click(0.07, frequency: 1_100, using: &random)
      let second = click(0.1, frequency: 1_700, using: &random)
      return finish(sequence([first, silence(0.05), second]), peak: 0.5)
    case .impact(let surface):
      return impact(surface, using: &random)
    case .enemySpawn:
      var rise = sweep(0.7, from: 90, to: 700)
      tremolo(&rise, frequency: 24)
      return finish(rise, peak: 0.6)
    case .enemyHit:
      var clank = tones(0.18, [520, 1_370, 2_210])
      decay(&clank, rate: 22)
      return finish(clank, peak: 0.6)
    case .enemyAttack:
      var buzz = sweep(0.4, from: 320, to: 110)
      clip(&buzz, drive: 4)
      tremolo(&buzz, frequency: 40)
      return finish(buzz, peak: 0.65)
    case .enemyDestroyed:
      // The drive winds down while the power cell whines up towards the blast.
      var down = sweep(0.8, from: 420, to: 60)
      decay(&down, rate: 4)
      var overload = sweep(0.8, from: 500, to: 2_400)
      tremolo(&overload, frequency: 32)
      return finish(mix(down, overload), peak: 0.55)
    case .enemyExploded:
      var blast = noise(0.9, using: &random)
      lowPass(&blast, cutoff: 1_400)
      decay(&blast, rate: 5)
      var whine = sweep(0.9, from: 900, to: 40)
      decay(&whine, rate: 4)
      return finish(mix(blast, whine), peak: 0.85)
    case .playerDamaged:
      var thud = sweep(0.3, from: 220, to: 60)
      clip(&thud, drive: 2)
      decay(&thud, rate: 12)
      return finish(thud, peak: 0.75)
    case .playerDied:
      var fall = sweep(1.4, from: 300, to: 35)
      decay(&fall, rate: 2)
      return finish(fall, peak: 0.8)
    case .waveStarted:
      return finish(melody([330, 330, 494], noteDuration: 0.16), peak: 0.55)
    case .waveCleared:
      return finish(melody([392, 523, 659], noteDuration: 0.14), peak: 0.5)
    case .matchWon:
      return finish(melody([392, 523, 659, 784, 1_047], noteDuration: 0.2), peak: 0.6)
    case .matchLost:
      return finish(melody([330, 262, 208, 165], noteDuration: 0.32), peak: 0.6)
    case .surf:
      return surf(using: &random)
    }
  }

  // MARK: - Recipes

  private static func impact(_ surface: Surface, using random: inout SeededGenerator) -> [Float] {
    var grit = noise(0.2, using: &random)
    switch surface {
    case .sand:
      lowPass(&grit, cutoff: 900)
      decay(&grit, rate: 25)
      return finish(grit, peak: 0.45)
    case .stone:
      lowPass(&grit, cutoff: 3_500)
      decay(&grit, rate: 40)
      return finish(grit, peak: 0.55)
    case .metal:
      var ring = tones(0.35, [1_250, 2_930, 4_410])
      decay(&ring, rate: 12)
      return finish(ring, peak: 0.5)
    case .glass:
      var ring = tones(0.25, [3_100, 4_700, 6_900])
      decay(&ring, rate: 16)
      decay(&grit, rate: 45)
      return finish(mix(ring, grit), peak: 0.5)
    case .foliage:
      lowPass(&grit, cutoff: 6_000)
      tremolo(&grit, frequency: 55)
      decay(&grit, rate: 14)
      return finish(grit, peak: 0.3)
    }
  }

  /// A seamless loop: two swelling waves over filtered noise, the tail crossfaded into the head.
  private static func surf(using random: inout SeededGenerator) -> [Float] {
    let length = count(surfDuration)
    let overlap = count(0.5)
    var wash = noise(surfDuration + 0.5, using: &random)
    lowPass(&wash, cutoff: 1_200)
    var loop = Array(wash[0..<length])
    for index in 0..<overlap {
      let angle = Float(index) / Float(overlap) * .pi / 2
      loop[index] = wash[index] * sin(angle) + wash[length + index] * cos(angle)
    }
    for index in loop.indices {
      let swell = sin(Float(index) / Float(length) * 2 * .pi)
      loop[index] *= 0.2 + 0.8 * swell * swell
    }
    return normalized(loop, peak: 0.5)
  }

  // MARK: - Building blocks

  private static func count(_ duration: Double) -> Int {
    Int(duration * sampleRate)
  }

  private static func silence(_ duration: Double) -> [Float] {
    [Float](repeating: 0, count: count(duration))
  }

  private static func noise(_ duration: Double, using random: inout SeededGenerator) -> [Float] {
    (0..<count(duration)).map { _ in random.float(in: -1...1) }
  }

  /// A sine whose frequency moves exponentially from `start` to `end`.
  private static func sweep(_ duration: Double, from start: Float, to end: Float) -> [Float] {
    let length = count(duration)
    var phase: Float = 0
    return (0..<length).map { index in
      let frequency = start * pow(end / start, Float(index) / Float(length))
      phase += 2 * .pi * frequency / Float(sampleRate)
      return sin(phase)
    }
  }

  private static func tones(_ duration: Double, _ frequencies: [Float]) -> [Float] {
    (0..<count(duration)).map { index in
      let time = Float(index) / Float(sampleRate)
      return frequencies.reduce(0) { $0 + sin(2 * .pi * $1 * time) }
    }
  }

  private static func click(
    _ duration: Double, frequency: Float, using random: inout SeededGenerator
  ) -> [Float] {
    var snap = noise(duration, using: &random)
    lowPass(&snap, cutoff: frequency * 2)
    var ping = tones(duration, [frequency])
    decay(&snap, rate: 90)
    decay(&ping, rate: 60)
    return mix(snap, ping)
  }

  private static func melody(_ frequencies: [Float], noteDuration: Double) -> [Float] {
    sequence(
      frequencies.map { frequency in
        var note = tones(noteDuration, [frequency, frequency * 2])
        decay(&note, rate: 7)
        fade(&note)
        return note
      })
  }

  private static func sequence(_ parts: [[Float]]) -> [Float] {
    Array(parts.joined())
  }

  private static func mix(_ a: [Float], _ b: [Float]) -> [Float] {
    (0..<max(a.count, b.count)).map { index in
      (index < a.count ? a[index] : 0) + (index < b.count ? b[index] : 0)
    }
  }

  private static func lowPass(_ samples: inout [Float], cutoff: Float) {
    let blend = 1 - exp(-2 * .pi * cutoff / Float(sampleRate))
    var value: Float = 0
    for index in samples.indices {
      value += blend * (samples[index] - value)
      samples[index] = value
    }
  }

  private static func decay(_ samples: inout [Float], rate: Float) {
    for index in samples.indices {
      samples[index] *= exp(-rate * Float(index) / Float(sampleRate))
    }
  }

  private static func tremolo(_ samples: inout [Float], frequency: Float) {
    for index in samples.indices {
      let time = Float(index) / Float(sampleRate)
      samples[index] *= 0.6 + 0.4 * sin(2 * .pi * frequency * time)
    }
  }

  private static func clip(_ samples: inout [Float], drive: Float) {
    for index in samples.indices {
      samples[index] = tanh(samples[index] * drive)
    }
  }

  /// Short ramps at both ends, so a sound starts and stops without a click.
  private static func fade(_ samples: inout [Float]) {
    let ramp = min(count(0.003), samples.count / 2)
    for index in 0..<ramp {
      let gain = Float(index) / Float(ramp)
      samples[index] *= gain
      samples[samples.count - 1 - index] *= gain
    }
  }

  private static func normalized(_ samples: [Float], peak: Float) -> [Float] {
    let loudest = samples.reduce(0) { max($0, abs($1)) }
    guard loudest > 0 else { return samples }
    return samples.map { $0 * peak / loudest }
  }

  private static func finish(_ samples: [Float], peak: Float) -> [Float] {
    var result = normalized(samples, peak: peak)
    fade(&result)
    return result
  }
}
