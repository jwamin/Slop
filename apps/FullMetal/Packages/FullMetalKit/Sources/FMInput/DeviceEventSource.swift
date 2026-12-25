/// Where `DeviceInput` gets device events: GameController in the app, a fake in tests.
@MainActor
public protocol DeviceEventSource: AnyObject {
  /// Starts delivering events. Devices already connected are reported before this returns.
  func start(sending handler: @escaping (DeviceEvent) -> Void)
}
