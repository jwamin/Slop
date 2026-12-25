#if !targetEnvironment(simulator)
  import SwiftUI

  #if os(macOS)
    import AppKit

    /// The layer the game is drawn into, sized in pixels.
    struct MetalView: NSViewRepresentable {
      let loop: RenderLoop

      func makeNSView(context: Context) -> MetalLayerView {
        MetalLayerView(loop: loop)
      }

      func updateNSView(_ view: MetalLayerView, context: Context) {}
    }

    final class MetalLayerView: NSView {
      private let loop: RenderLoop
      private let metalLayer = CAMetalLayer()

      init(loop: RenderLoop) {
        self.loop = loop
        super.init(frame: .zero)
        // Assigned before `wantsLayer`, which makes this view host the layer.
        layer = metalLayer
        wantsLayer = true
      }

      @available(*, unavailable)
      required init?(coder: NSCoder) {
        fatalError("not used")
      }

      // Game keys are read through GameController. Taking them here stops the alert sound.
      override var acceptsFirstResponder: Bool { true }

      override func keyDown(with event: NSEvent) {}

      override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else {
          loop.detach(metalLayer)
          return
        }
        window.makeFirstResponder(self)
        updateSize()
        loop.attach(metalLayer)
      }

      override func setFrameSize(_ newSize: NSSize) {
        super.setFrameSize(newSize)
        updateSize()
      }

      override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        updateSize()
      }

      private func updateSize() {
        let scale = window?.backingScaleFactor ?? 1
        metalLayer.contentsScale = scale
        let size = convertToBacking(bounds.size)
        if size.width >= 1, size.height >= 1 {
          metalLayer.drawableSize = size
        }
      }
    }
  #else
    import UIKit

    /// The layer the game is drawn into, sized in pixels.
    struct MetalView: UIViewRepresentable {
      let loop: RenderLoop

      func makeUIView(context: Context) -> MetalLayerView {
        MetalLayerView(loop: loop)
      }

      func updateUIView(_ view: MetalLayerView, context: Context) {}
    }

    final class MetalLayerView: UIView {
      private let loop: RenderLoop

      override class var layerClass: AnyClass { CAMetalLayer.self }

      private var metalLayer: CAMetalLayer? { layer as? CAMetalLayer }

      init(loop: RenderLoop) {
        self.loop = loop
        super.init(frame: .zero)
        isUserInteractionEnabled = false
      }

      @available(*, unavailable)
      required init?(coder: NSCoder) {
        fatalError("not used")
      }

      override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let metalLayer else { return }
        if window == nil {
          loop.detach(metalLayer)
        } else {
          loop.attach(metalLayer)
          setNeedsLayout()
        }
      }

      override func layoutSubviews() {
        super.layoutSubviews()
        guard let metalLayer else { return }
        let scale = traitCollection.displayScale
        contentScaleFactor = scale
        let size = CGSize(width: bounds.width * scale, height: bounds.height * scale)
        if size.width >= 1, size.height >= 1 {
          metalLayer.drawableSize = size
        }
      }
    }
  #endif
#endif
