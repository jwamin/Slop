import FMCore
import Metal

/// What the app hands to FMRender.
///
/// Shaders are compiled into the app target, so the app supplies their library
/// (`device.makeDefaultLibrary()`). Metal 4 code in this module must be inside
/// `#if !targetEnvironment(simulator)`.
public struct RendererResources {
  public let device: any MTLDevice
  public let library: any MTLLibrary
  public let world: WorldData

  /// Creates the renderer's inputs.
  public init(device: any MTLDevice, library: any MTLLibrary, world: WorldData) {
    self.device = device
    self.library = library
    self.world = world
  }
}
