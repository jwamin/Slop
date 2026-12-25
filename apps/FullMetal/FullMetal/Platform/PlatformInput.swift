import FMInput

/// Builds the input source for the platform the app is running on.
enum PlatformInput {
  /// Creates the GameController input source. Keep one for the life of the app.
  static func makeInputSource() -> DeviceInput {
    #if os(macOS)
      let capture = MacPointerCapture()
    #else
      let capture = PadPointerCapture()
    #endif
    return DeviceInput(source: GameControllerEventSource(), pointerCapture: capture)
  }
}
