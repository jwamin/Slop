#if !targetEnvironment(simulator)
  import Metal

  /// The scene's render targets, all at render size. Recreated when the size changes.
  struct FrameTargets {
    static let colorFormat = MTLPixelFormat.rgba16Float
    static let motionFormat = MTLPixelFormat.rg16Float
    static let depthFormat = MTLPixelFormat.depth32Float

    let size: SIMD2<Int>
    /// Linear HDR scene colour.
    let color: any MTLTexture
    /// `previousUV - currentUV`, without jitter.
    let motion: any MTLTexture
    /// Reverse-Z; 0 is sky.
    let depth: any MTLTexture

    var all: [any MTLTexture] { [color, motion, depth] }

    init(device: any MTLDevice, size: SIMD2<Int>, residency: Residency) throws {
      self.size = size
      color = try Self.makeTexture(
        device: device, format: Self.colorFormat, size: size, label: "scene color")
      motion = try Self.makeTexture(
        device: device, format: Self.motionFormat, size: size, label: "scene motion")
      depth = try Self.makeTexture(
        device: device, format: Self.depthFormat, size: size, label: "scene depth")
      all.forEach(residency.add)
    }

    /// A private render target that shaders can read.
    static func makeTexture(
      device: any MTLDevice, format: MTLPixelFormat, size: SIMD2<Int>, label: String
    ) throws -> any MTLTexture {
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: format, width: size.x, height: size.y, mipmapped: false)
      descriptor.usage = [.renderTarget, .shaderRead]
      descriptor.storageMode = .private
      guard let texture = device.makeTexture(descriptor: descriptor) else {
        throw RendererError.creationFailed(label)
      }
      texture.label = label
      return texture
    }
  }
#endif
