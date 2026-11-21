//
//  ComingSoonView.swift
//  jossy.tools
//

import SwiftUI

/// Placeholder for tools that land in a later milestone.
struct ComingSoonView: View {
    let tool: ToolKind
    let milestone: String
    @AppStorage(SettingsKey.calmMode) private var calmMode = SettingsDefault.calmMode

    var body: some View {
        ContentUnavailableView {
            Label(tool.name, systemImage: tool.systemImage)
        } description: {
            Text(TinkerCopy.comingSoon.text(calm: calmMode))
            Text("Planned for \(milestone).")
                .font(.footnote)
        }
        .navigationTitle(tool.name)
    }
}

#Preview {
    NavigationStack {
        ComingSoonView(tool: .explainer, milestone: "M6")
    }
}
