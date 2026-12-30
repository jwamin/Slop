import SwiftUI

@main
struct FullMetalApp: App {
  @State private var model = GameModel()

  var body: some Scene {
    #if os(macOS)
      // One window: there is one input source and one renderer.
      Window("FullMetal", id: "game") {
        RootView(model: model)
          .frame(minWidth: 640, minHeight: 400)
      }
      .defaultSize(width: 1280, height: 800)
    #else
      WindowGroup {
        RootView(model: model)
          .statusBarHidden()
          .persistentSystemOverlays(.hidden)
      }
    #endif
  }
}
