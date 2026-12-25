import FMCore
import SwiftUI

/// A menu choice. The selection is shown by colour, arrows and size; at accessibility text
/// sizes the arrows give way to a heavier outline.
struct MenuButton: View {
  let item: MenuItem
  let isSelected: Bool
  let perform: (MenuAction) -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.dynamicTypeSize) private var typeSize
  @Environment(\.interfaceScale) private var scaled

  var body: some View {
    let isLarge = typeSize.isAccessibilitySize
    Button {
      perform(item.action)
    } label: {
      HStack(spacing: scaled(Space.x1)) {
        if !item.isEnabled {
          Image(systemName: "lock.fill").accessibilityHidden(true)
        } else if !isLarge {
          arrow("arrowtriangle.right.fill")
        }
        Text(item.title)
          .lineLimit(2)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
          .frame(maxWidth: .infinity)
        if !isLarge {
          arrow("arrowtriangle.left.fill")
        }
      }
      .textRole(.heading)
      .minimumScaleFactor(0.6)
      .foregroundStyle(Palette.navy.color)
      .padding(.horizontal, scaled(Space.x2))
      .padding(.vertical, scaled(Space.half))
      .frame(minHeight: scaled(Size.target))
      .block(
        isSelected ? Palette.sunny : Palette.cream, radius: Radius.small,
        hasShadow: item.isEnabled,
        outline: isSelected && isLarge ? Stroke.heavy : Stroke.outline
      )
      .contentShape(Rectangle())
    }
    .buttonStyle(UndimmedButtonStyle())
    // Keys and controller buttons arrive as `MenuCommand`; system focus would act twice.
    .focusable(false)
    .disabled(!item.isEnabled)
    .scaleEffect(isSelected && !reduceMotion ? Motion.selectedScale : 1)
    .animation(reduceMotion ? nil : .easeOut(duration: Motion.quick), value: isSelected)
    .accessibilityAddTraits(isSelected ? .isSelected : [])
    .id(item.action)
  }

  private func arrow(_ symbol: String) -> some View {
    Image(systemName: symbol)
      .opacity(isSelected ? 1 : 0)
      .accessibilityHidden(true)
  }
}

/// Shows the label as drawn. The system styles dim disabled buttons, which costs contrast; the
/// lock and missing shadow say "disabled" instead.
private struct UndimmedButtonStyle: ButtonStyle {
  func makeBody(configuration: Configuration) -> some View {
    configuration.label
  }
}
