#if os(iOS)
  import FMCore
  import FMInput
  import UIKit

  /// Asks iPadOS to lock the pointer. The system may refuse, and iPhone is expected to.
  ///
  /// UIKit takes the preference from the window's root view controller, so the first request
  /// wraps the existing root in a `PointerLockViewController`.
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
      if let window = keyWindow, let root = window.rootViewController {
        let host = root as? PointerLockViewController ?? wrap(root, in: window)
        host.wantsPointerLock = captured
      }
      refresh()
    }

    /// Publishes what the system has decided. A grant arrives later, by notification.
    private func refresh() {
      if !isWanted {
        pointerLock = .released
      } else if keyWindow?.windowScene?.pointerLockState?.isLocked == true {
        pointerLock = .locked
      } else {
        pointerLock = .unavailable
      }
    }

    private var keyWindow: UIWindow? {
      UIApplication.shared.connectedScenes
        .compactMap { ($0 as? UIWindowScene)?.keyWindow }
        .first
    }

    private func wrap(
      _ root: UIViewController, in window: UIWindow
    ) -> PointerLockViewController {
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
