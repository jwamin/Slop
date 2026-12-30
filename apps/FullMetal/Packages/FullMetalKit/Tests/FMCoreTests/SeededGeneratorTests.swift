import FMCore
import Testing

struct SeededGeneratorTests {
  @Test func matchesSplitMix64ReferenceValue() {
    var generator = SeededGenerator(seed: 0)
    #expect(generator.next() == 0xE220_A839_7B1D_CDAF)
  }

  @Test func sameSeedGivesSameSequence() {
    var a = SeededGenerator(seed: 42)
    var b = SeededGenerator(seed: 42)
    for _ in 0..<100 {
      #expect(a.float(in: -3...3) == b.float(in: -3...3))
      #expect(a.int(below: 7) == b.int(below: 7))
    }
  }

  @Test func valuesStayInRange() {
    var generator = SeededGenerator(seed: 7)
    for _ in 0..<10_000 {
      let unit = generator.nextUnitFloat()
      #expect(unit >= 0 && unit < 1)
      #expect((0..<5).contains(generator.int(below: 5)))
    }
  }
}
