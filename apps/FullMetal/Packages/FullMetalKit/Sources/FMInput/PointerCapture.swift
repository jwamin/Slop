import FMCore

/// The platform's way of hiding and locking the pointer, implemented by the app.
///
/// The members have the meaning of those with the same names on `InputSource`.
@MainActor
public protocol PointerCapture: AnyObject {
  var pointerLock: PointerLock { get }
  var onPointerLockChanged: ((PointerLock) -> Void)? { get set }
  func setPointerCaptured(_ captured: Bool)
}
