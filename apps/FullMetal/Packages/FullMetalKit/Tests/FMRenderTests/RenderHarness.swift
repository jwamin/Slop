#if !targetEnvironment(simulator)
  import CoreGraphics
  import FMCore
  import FMShaderTypes
  import Foundation
  import ImageIO
  import Metal
  import Testing

  @testable import FMRender

  /// Package tests have no app bundle, so they compile the app's shader sources themselves.
  enum ShaderSources {
    /// `extra` is appended, for kernels a test needs to call shader functions.
    static func makeLibrary(device: any MTLDevice, extra: String = "") throws -> any MTLLibrary {
      var root = URL(filePath: #filePath)
      for _ in 0..<5 { root.deleteLastPathComponent() }
      let header = root.appending(
        path: "Packages/FullMetalKit/Sources/FMShaderTypes/include/FMShaderTypes.h")
      let shaders = root.appending(path: "FullMetal/Shaders")
      let names = try #require(FileManager.default.enumerator(atPath: shaders.path()))
        .compactMap { $0 as? String }.sorted()

      // Local includes are dropped: the headers come first, FMCommon.h before the others.
      let headers = names.filter { $0.hasSuffix(".h") }
        .sorted { a, b in a == "FMCommon.h" || (b != "FMCommon.h" && a < b) }
      let local = headers + names.filter { $0.hasSuffix(".metal") }
      let files = [header] + local.map { shaders.appending(path: $0) }
      let source = try (files.map { try String(contentsOf: $0, encoding: .utf8) } + [extra])
        .joined(separator: "\n")
        .split(separator: "\n", omittingEmptySubsequences: false)
        .filter { !$0.hasPrefix("#include \"") && !$0.hasPrefix("#pragma once") }
        .joined(separator: "\n")

      let options = MTLCompileOptions()
      options.languageVersion = .version4_0
      return try device.makeLibrary(source: source, options: options)
    }
  }

  struct RenderHarness {
    let device: any MTLDevice
    let renderer: Renderer

    init(world: WorldData = TestScene.makeWorld()) throws {
      device = try #require(MTLCreateSystemDefaultDevice())
      renderer = try Renderer(
        resources: RendererResources(
          device: device, library: ShaderSources.makeLibrary(device: device), world: world))
    }

    func makeOutput(width: Int, height: Int) throws -> any MTLTexture {
      let descriptor = MTLTextureDescriptor.texture2DDescriptor(
        pixelFormat: Renderer.outputPixelFormat, width: width, height: height, mipmapped: false)
      descriptor.usage = [.renderTarget, .shaderRead]
      descriptor.storageMode = .private
      return try #require(device.makeTexture(descriptor: descriptor))
    }

    /// Copies a texture to the CPU after the renderer is idle.
    func read<Texel: BitwiseCopyable>(_ texture: any MTLTexture, as: Texel.Type) throws -> Image<
      Texel
    > {
      try renderer.waitUntilIdle()
      let rowBytes = texture.width * MemoryLayout<Texel>.stride
      let length = rowBytes * texture.height
      let buffer = try #require(device.makeBuffer(length: length, options: .storageModeShared))
      let queue = try #require(device.makeCommandQueue())
      let commands = try #require(queue.makeCommandBuffer())
      let blit = try #require(commands.makeBlitCommandEncoder())
      blit.copy(
        from: texture, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(),
        sourceSize: MTLSize(width: texture.width, height: texture.height, depth: 1),
        to: buffer, destinationOffset: 0, destinationBytesPerRow: rowBytes,
        destinationBytesPerImage: length)
      blit.endEncoding()
      commands.commit()
      commands.waitUntilCompleted()
      let texels = buffer.contents().bindMemory(
        to: Texel.self, capacity: texture.width * texture.height)
      return Image(
        width: texture.width, height: texture.height,
        texels: Array(
          UnsafeBufferPointer(start: texels, count: texture.width * texture.height)))
    }

    func readMotion() throws -> Image<SIMD2<Float16>> {
      try read(try #require(renderer.targets).motion, as: SIMD2<Float16>.self)
    }

    func readDepth() throws -> Image<Float> {
      // Depth textures can be blitted to a buffer as 32-bit floats.
      try read(try #require(renderer.targets).depth, as: Float.self)
    }
  }

  struct Image<Texel> {
    let width: Int
    let height: Int
    let texels: [Texel]

    /// The texel at a position given as fractions of the size, from the top left.
    subscript(u: Double, v: Double) -> Texel {
      texels[Int(v * Double(height)) * width + Int(u * Double(width))]
    }
  }

  /// Writes a BGRA image as a PNG.
  func writePNG(_ image: Image<UInt32>, to url: URL) throws {
    let data = image.texels.withUnsafeBytes { Data($0) }
    let provider = try #require(CGDataProvider(data: data as CFData))
    let info = CGBitmapInfo(
      rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
    let colorSpace = try #require(CGColorSpace(name: CGColorSpace.sRGB))
    let cgImage = try #require(
      CGImage(
        width: image.width, height: image.height, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: image.width * 4, space: colorSpace,
        bitmapInfo: info, provider: provider, decode: nil, shouldInterpolate: false,
        intent: .defaultIntent))
    let destination = try #require(
      CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil))
    CGImageDestinationAddImage(destination, cgImage, nil)
    #expect(CGImageDestinationFinalize(destination))
  }
#endif
