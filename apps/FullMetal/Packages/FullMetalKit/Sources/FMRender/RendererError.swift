/// Why the renderer could not be created or could not draw a frame.
public enum RendererError: Error, Equatable {
  /// The device has no Metal 4. Show the unsupported screen.
  case unsupportedDevice
  /// The scene refers to a mesh or material that does not exist.
  case invalidScene(String)
  /// Metal could not create the named object.
  case creationFailed(String)
  /// The offscreen texture has the wrong pixel format or usage.
  case invalidTarget
  /// The GPU did not finish an earlier frame in time.
  case timedOut
  /// The GPU reported an error for an earlier frame.
  case gpuFailure(String)
}
