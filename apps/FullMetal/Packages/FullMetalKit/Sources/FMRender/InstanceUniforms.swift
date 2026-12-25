import FMShaderTypes
import simd

extension FMInstanceUniforms {
  init(model: simd_float4x4, previousModel: simd_float4x4, material: Int, highlight: Float) {
    self.init()
    self.model = model
    self.previousModel = previousModel
    let upper = simd_float3x3(
      SIMD3(model.columns.0.x, model.columns.0.y, model.columns.0.z),
      SIMD3(model.columns.1.x, model.columns.1.y, model.columns.1.z),
      SIMD3(model.columns.2.x, model.columns.2.y, model.columns.2.z))
    normalMatrix = upper.inverse.transpose
    materialIndex = UInt32(material)
    self.highlight = highlight
  }
}

extension simd_float4x4 {
  var translation: SIMD3<Float> { SIMD3(columns.3.x, columns.3.y, columns.3.z) }
}
