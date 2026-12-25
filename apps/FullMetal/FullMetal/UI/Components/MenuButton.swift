import FMCore
import SwiftUI

/// A menu choice. The selection is shown by colour, an arrow and size.
struct MenuButton: View {
  let item: MenuItem
  let isSelected: Bool
  let perform: (MenuAction) -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button {
      perform(item.action)
    } label: {
      HStack(spacing: Space.x1) {
        Image(systemName: item.isEnabled ? "arrowtriangle.right.fill" : "lock.fill")
          .opacity(isSelected || !item.isEnabled ? 1 : 0)
          .accessibilityHidden(true)
        Text(item.title)
          .frame(maxWidth: .infinity)
        Image(systemName: "arrowtriangle.left.fill")
          .opacity(isSelected ? 1 : 0)
          .accessibilityHidden(true)
      }
      .textRole(.heading)
      .lineLimit(1)
      .minimumScaleFactor(0.6)
      .foregroundStyle(Palette.navy.color)
      .padding(.horizontal, Space.x2)
      .frame(minHeight: Size.target)
      .block(
        isSelected ? Palette.sunny : Palette.cream, radius: Radius.small,
        hasShadow: item.isEnabled
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    // Keys and controller buttons arrive as `MenuCommand`; system focus would act twice.
    .focusable(false)
    .disabled(!item.isEnabled)
    .compositingGroup()
    .opacity(item.isEnabled ? 1 : Opacity.disabled)
    .scaleEffect(isSelected && !reduceMotion ? Motion.selectedScale : 1)
    .animation(reduceMotion ? nil : .easeOut(duration: Motion.quick), value: isSelected)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
  }
}
