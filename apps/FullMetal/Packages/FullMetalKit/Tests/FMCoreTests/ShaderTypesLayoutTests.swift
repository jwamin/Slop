import FMShaderTypes
import Testing

/// The expected numbers are the ones the header asserts for C and MSL.
struct ShaderTypesLayoutTests {
  private func check<T>(_: T.Type, _ expected: Int) {
    #expect(MemoryLayout<T>.stride == expected, "\(T.self)")
  }

  @Test func swiftStrideMatchesC() {
    check(FMVertex.self, 48)
    check(FMMaterial.self, 48)
    check(FMInstanceUniforms.self, 192)
    check(FMPointLight.self, 48)
    check(FMShockwave.self, 32)
    check(FMShockwaveList.self, 272)
    check(FMSkyParameters.self, 96)
    check(FMWave.self, 24)
    check(FMWaterParameters.self, 176)
    check(FMTerrainParameters.self, 24)
    check(FMFrameUniforms.self, 544)
  }
}
