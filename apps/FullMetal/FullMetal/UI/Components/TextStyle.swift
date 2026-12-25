import SwiftUI

private struct TextStyleModifier: ViewModifier {
  private let role: TextRole
  @ScaledMetric private var size: CGFloat
  @Environment(\.interfaceScale) private var scaled

  init(role: TextRole) {
    self.role = role
    _size = ScaledMetric(wrappedValue: role.size, relativeTo: role.relativeStyle)
  }

  func body(content: Content) -> some View {
    content.font(.system(size: scaled(size), weight: role.weight, design: .rounded))
  }
}

extension View {
  /// Sets one of the five text sizes, following Dynamic Type.
  func textRole(_ role: TextRole) -> some View {
    modifier(TextStyleModifier(role: role))
  }
}
