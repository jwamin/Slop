#if os(iOS)
  import FMCore
  import FMInput
  import UIKit

  /// Asks iPadOS to lock the pointer. The system may refuse; other devices never ask.
  ///
  /// UIKit takes the preference from the window's root view controller, so the first request
  /// on an iPad wraps the existing root in a `PointerLockViewController`.
  final class PadPointerCapture: PointerCapture {
    var onPointerLockChanged: ((PointerLock) -> Void)?
    private(set) var pointerLock = PointerLock.released {
      didSet {
        if pointerLock != oldValue {
          onPointerLockChanged?(pointerLock)
        }
      }
    }

    private var isWanted = false
    /// The container asking for the lock, which is the one to release and to ask about.
    private weak var lockingHost: PointerLockViewController?
    private var observer: (any NSObjectProtocol)?

    init() {
      observer = NotificationCenter.default.addObserver(
        forName: UIPointerLockState.didChangeNotification, object: nil, queue: .main
      ) { [weak self] _ in
        MainActor.assumeIsolated {
          self?.refresh()
        }
      }
    }

    isolated deinit {
      if let observer {
        NotificationCenter.default.removeObserver(observer)
      }
    }

    func setPointerCaptured(_ captured: Bool) {
      isWanted = captured
      let host = captured ? activeHost() : nil
      if lockingHost !== host {
        lockingHost?.wantsPointerLock = false
        lockingHost = host
      }
      host?.wantsPointerLock = true
      refresh()
    }

    /// Publishes what the system has decided. A grant arrives later, by notification.
    private func refresh() {
      if !isWanted {
        pointerLock = .released
      } else if lockingHost?.view.window?.windowScene?.pointerLockState?.isLocked == true {
        pointerLock = .locked
      } else {
        pointerLock = .unavailable
      }
    }

    /// The container in the scene being used, installed if need be. Only iPads have one.
    private func activeHost() -> PointerLockViewController? {
      guard UIDevice.current.userInterfaceIdiom == .pad else { return nil }
      let scene = UIApplication.shared.connectedScenes
        .compactMap { $0 as? UIWindowScene }
        .first { $0.activationState == .foregroundActive }
      guard let window = scene?.keyWindow, let root = window.rootViewController else {
        return nil
      }
      if let host = root as? PointerLockViewController {
        return host
      }
      let host = PointerLockViewController()
      window.rootViewController = host
      host.embed(root)
      return host
    }
  }

  /// A container that states whether the pointer should be locked.
  final class PointerLockViewController: UIViewController {
    var wantsPointerLock = false {
      didSet { setNeedsUpdateOfPrefersPointerLocked() }
    }

    override var prefersPointerLocked: Bool { wantsPointerLock }

    override var childForStatusBarHidden: UIViewController? { children.first }

    override var childForStatusBarStyle: UIViewController? { children.first }

    override var childForHomeIndicatorAutoHidden: UIViewController? { children.first }

    override var childForScreenEdgesDeferringSystemGestures: UIViewController? { children.first }

    func embed(_ child: UIViewController) {
      addChild(child)
      child.view.frame = view.bounds
      child.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      view.addSubview(child.view)
      child.didMove(toParent: self)
    }
  }
#endif
