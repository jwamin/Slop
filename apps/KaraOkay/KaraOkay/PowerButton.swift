//
//  PowerButton.swift
//  KaraOkay
//

import SwiftUI

/// Big round monitoring switch. Glows red while on air.
struct PowerButton: View {
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: AppGlyph.power)
                .font(.system(size: 30, weight: .semibold))
                .frame(width: 76, height: 76)
        }
        .buttonStyle(PowerButtonStyle(isOn: isOn))
        .sensoryFeedback(trigger: isOn) { _, nowOn in nowOn ? .start : .stop }
        .accessibilityLabel(isOn ? "Stop monitoring" : "Start monitoring")
        .accessibilityValue(isOn ? "On air" : "Off")
    }
}

private struct PowerButtonStyle: ButtonStyle {
    let isOn: Bool

    private var fill: LinearGradient {
        isOn
            ? LinearGradient(
                colors: [Color(red: 1.0, green: 0.30, blue: 0.28), Color(red: 0.78, green: 0.06, blue: 0.12)],
                startPoint: .top, endPoint: .bottom)
            : LinearGradient(
                colors: [Color(.systemGray4), Color(.systemGray3)],
                startPoint: .top, endPoint: .bottom)
    }

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        return configuration.label
            .foregroundStyle(isOn ? Color.white : Color.primary.opacity(0.7))
            .background {
                Circle()
                    .fill(fill)
                    // Light rim along the top edge gives the cap a raised, tactile look.
                    .overlay {
                        Circle().strokeBorder(
                            LinearGradient(
                                colors: [.white.opacity(0.55), .white.opacity(0)],
                                startPoint: .top, endPoint: .center),
                            lineWidth: 2.5)
                    }
            }
            // Pressing sinks the cap: smaller, with a tighter, lower shadow.
            .shadow(
                color: isOn ? Color.red.opacity(0.55) : Color.black.opacity(0.25),
                radius: pressed ? 3 : 8,
                y: pressed ? 1 : 3
            )
            .scaleEffect(pressed ? 0.94 : 1)
            .animation(.spring(duration: 0.25, bounce: 0.3), value: pressed)
            .animation(.easeInOut(duration: 0.3), value: isOn)
            .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.9), trigger: pressed) { _, isPressed in
                isPressed
            }
    }
}

#Preview {
    HStack(spacing: 40) {
        PowerButton(isOn: false) {}
        PowerButton(isOn: true) {}
    }
    .padding(40)
}
