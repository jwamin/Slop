#if os(macOS)
  import AppKit
  import CoreGraphics
  import FMCore
  import FMInput

  /// Hides the cursor and detaches it from the mouse while the game is being played.
  ///
  /// The lock is lost when the app or its window stops being key. While locked, key presses
  /// without Command are swallowed: the game reads them through GameController, and AppKit
  /// would otherwise beep.
  final class MacPointerCapture: PointerCapture {
    var onPointerLockChanged: ((PointerLock) -> Void)?
    private(set) var pointerLock = PointerLock.released {
      didSet {
        if pointerLock != oldValue {
          onPointerLockChanged?(pointerLock)
        }
      }
    }

    private var keyMonitor: Any?
    private var observers: [any NSObjectProtocol] = []

    init() {
      for name in [
        NSApplication.didResignActiveNotification, NSWindow.didResignKeyNotification,
      ] {
        let observer = NotificationCenter.default.addObserver(
          forName: name, object: nil, queue: .main
        ) { [weak self] _ in
          MainActor.assumeIsolated {
            self?.loseLock()
          }
        }
        observers.append(observer)
      }
    }

    isolated deinit {
      unlock()
      observers.forEach(NotificationCenter.default.removeObserver)
    }

    func setPointerCaptured(_ captured: Bool) {
      guard captured else {
        unlock()
        pointerLock = .released
        return
      }
      guard pointerLock != .locked else { return }
      pointerLock = lock() ? .locked : .unavailable
    }

    private func loseLock() {
      guard pointerLock == .locked else { return }
      unlock()
      pointerLock = .unavailable
    }

    private func lock() -> Bool {
      guard NSApp.isActive, let window = NSApp.keyWindow, let primary = NSScreen.screens.first
      else { return false }
      // Park the cursor inside the window so that clicks cannot reach another app.
      // Core Graphics measures y downwards from the top of the primary screen.
      let centre = CGPoint(x: window.frame.midX, y: primary.frame.height - window.frame.midY)
      CGWarpMouseCursorPosition(centre)
      guard CGAssociateMouseAndMouseCursorPosition(0) == .success else { return false }
      NSCursor.hide()
      keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { event in
        event.modifierFlags.contains(.command) ? event : nil
      }
      return true
    }

    private func unlock() {
      guard pointerLock == .locked else { return }
      CGAssociateMouseAndMouseCursorPosition(1)
      NSCursor.unhide()
      if let keyMonitor {
        NSEvent.removeMonitor(keyMonitor)
      }
      keyMonitor = nil
    }
  }
#endif
