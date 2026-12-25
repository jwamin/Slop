import Foundation
import GameController

#if os(macOS)
  import AppKit
#else
  import UIKit
#endif

/// Reads gamepads, keyboards and mice through the GameController framework.
///
/// Touch and virtual controllers are never used. Devices are usually reported a moment
/// after launch, not by the time `start(sending:)` returns.
@MainActor
public final class GameControllerEventSource: DeviceEventSource {
  private var send: ((DeviceEvent) -> Void)?
  private var observers: [any NSObjectProtocol] = []
  private var gamepads: Set<DeviceID> = []
  private var mice: Set<DeviceID> = []
  private var keyboard: ObjectIdentifier?

  /// Creates a source that is not listening yet.
  public init() {}

  isolated deinit {
    observers.forEach(NotificationCenter.default.removeObserver)
  }

  public func start(sending handler: @escaping (DeviceEvent) -> Void) {
    guard send == nil else { return }
    send = handler

    let connections: [Notification.Name] = [
      .GCControllerDidConnect, .GCKeyboardDidConnect, .GCMouseDidConnect,
    ]
    let disconnections: [Notification.Name] = [
      .GCControllerDidDisconnect, .GCKeyboardDidDisconnect, .GCMouseDidDisconnect,
    ]
    for name in connections {
      observe(name) { source, _ in source.synchronize() }
    }
    for name in disconnections {
      observe(name) { source, gone in source.synchronize(excluding: gone) }
    }
    #if os(macOS)
      let resign = NSApplication.didResignActiveNotification
    #else
      let resign = UIApplication.willResignActiveNotification
    #endif
    observe(resign) { source, _ in source.send?(.focusLost) }

    synchronize()
  }

  private func observe(
    _ name: Notification.Name,
    perform action: @escaping @MainActor (GameControllerEventSource, ObjectIdentifier?) -> Void
  ) {
    let observer = NotificationCenter.default.addObserver(
      forName: name, object: nil, queue: .main
    ) { [weak self] notification in
      let object = (notification.object as AnyObject?).map(ObjectIdentifier.init)
      MainActor.assumeIsolated {
        guard let self else { return }
        action(self, object)
      }
    }
    observers.append(observer)
  }

  /// Reports the difference between the known devices and the connected ones.
  ///
  /// - Parameter gone: A device that is disconnecting, in case it is still listed.
  private func synchronize(excluding gone: ObjectIdentifier? = nil) {
    synchronizeGamepads(excluding: gone)
    synchronizeKeyboard(excluding: gone)
    synchronizeMice(excluding: gone)
  }

  private func synchronizeGamepads(excluding gone: ObjectIdentifier?) {
    var current: Set<DeviceID> = []
    for controller in GCController.controllers() where ObjectIdentifier(controller) != gone {
      guard let gamepad = controller.extendedGamepad else { continue }
      let id = DeviceID(ObjectIdentifier(controller).hashValue)
      current.insert(id)
      guard !gamepads.contains(id) else { continue }
      controller.handlerQueue = .main
      send?(.gamepadConnected(id))
      gamepad.valueChangedHandler = { [weak self] gamepad, _ in
        let state = GamepadState(gamepad)
        MainActor.assumeIsolated {
          self?.send?(.gamepadChanged(id, state))
        }
      }
    }
    for id in gamepads.subtracting(current) {
      send?(.gamepadDisconnected(id))
    }
    gamepads = current
  }

  private func synchronizeKeyboard(excluding gone: ObjectIdentifier?) {
    var current = GCKeyboard.coalesced
    if let found = current, ObjectIdentifier(found) == gone {
      current = nil
    }
    let id = current.map(ObjectIdentifier.init)
    guard id != keyboard else { return }
    if keyboard != nil {
      send?(.keyboardDisconnected)
    }
    keyboard = id
    guard let current else { return }
    current.handlerQueue = .main
    send?(.keyboardConnected)
    current.keyboardInput?.keyChangedHandler = { [weak self] _, _, keyCode, isPressed in
      guard let key = InputKey(keyCode) else { return }
      MainActor.assumeIsolated {
        self?.send?(.keyChanged(key, isPressed: isPressed))
      }
    }
  }

  private func synchronizeMice(excluding gone: ObjectIdentifier?) {
    var current: Set<DeviceID> = []
    for mouse in GCMouse.mice() where ObjectIdentifier(mouse) != gone {
      let id = DeviceID(ObjectIdentifier(mouse).hashValue)
      current.insert(id)
      guard !mice.contains(id) else { continue }
      mouse.handlerQueue = .main
      send?(.mouseConnected(id))
      mouse.mouseInput?.mouseMovedHandler = { [weak self] _, deltaX, deltaY in
        MainActor.assumeIsolated {
          self?.send?(.mouseMoved(SIMD2(deltaX, deltaY)))
        }
      }
      mouse.mouseInput?.leftButton.pressedChangedHandler = { [weak self] _, _, isPressed in
        MainActor.assumeIsolated {
          self?.send?(.primaryButtonChanged(id, isPressed: isPressed))
        }
      }
    }
    for id in mice.subtracting(current) {
      send?(.mouseDisconnected(id))
    }
    mice = current
  }
}

extension GamepadState {
  fileprivate init(_ gamepad: GCExtendedGamepad) {
    self.init(
      leftStick: SIMD2(gamepad.leftThumbstick.xAxis.value, gamepad.leftThumbstick.yAxis.value),
      rightStick: SIMD2(gamepad.rightThumbstick.xAxis.value, gamepad.rightThumbstick.yAxis.value),
      rightTrigger: gamepad.rightTrigger.value,
      rightShoulder: gamepad.rightShoulder.isPressed,
      leftShoulder: gamepad.leftShoulder.isPressed,
      leftStickButton: gamepad.leftThumbstickButton?.isPressed ?? false,
      buttonA: gamepad.buttonA.isPressed,
      buttonB: gamepad.buttonB.isPressed,
      buttonX: gamepad.buttonX.isPressed,
      menuButton: gamepad.buttonMenu.isPressed,
      dpadUp: gamepad.dpad.up.isPressed,
      dpadDown: gamepad.dpad.down.isPressed,
      dpadLeft: gamepad.dpad.left.isPressed,
      dpadRight: gamepad.dpad.right.isPressed)
  }
}

extension InputKey {
  fileprivate init?(_ keyCode: GCKeyCode) {
    switch keyCode {
    case .keyW: self = .w
    case .keyA: self = .a
    case .keyS: self = .s
    case .keyD: self = .d
    case .keyR: self = .r
    case .keyP: self = .p
    case .upArrow: self = .upArrow
    case .downArrow: self = .downArrow
    case .leftArrow: self = .leftArrow
    case .rightArrow: self = .rightArrow
    case .leftShift: self = .leftShift
    case .rightShift: self = .rightShift
    case .escape: self = .escape
    case .returnOrEnter: self = .returnOrEnter
    case .keypadEnter: self = .keypadEnter
    case .spacebar: self = .space
    default: return nil
    }
  }
}
