//
//  ToneReaderView.swift
//  jossy.tools
//
//  SPEC §5.3. Placeholder until M3.
//

import SwiftUI

struct ToneReaderView: View {
    var body: some View {
        ComingSoonView(tool: .toneReader, milestone: "M3")
    }
}

#Preview {
    NavigationStack { ToneReaderView() }
}
