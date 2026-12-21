//
//  ToneRewriterView.swift
//  jossy.tools
//
//  SPEC §5.2. Placeholder until M3.
//

import SwiftUI

struct ToneRewriterView: View {
    var body: some View {
        ComingSoonView(tool: .toneRewriter, milestone: "M3")
    }
}

#Preview {
    NavigationStack { ToneRewriterView() }
}
