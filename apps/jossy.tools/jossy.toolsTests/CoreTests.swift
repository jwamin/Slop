//
//  CoreTests.swift
//  jossy.toolsTests
//

import Testing
@testable import jossy_tools

struct FractionalOrderTests {
    @Test func between() {
        #expect(FractionalOrder.between(1, 2) == 1.5)
        #expect(FractionalOrder.between(3, nil) == 4)
        #expect(FractionalOrder.between(nil, 0) == -1)
        #expect(FractionalOrder.between(nil, nil) == 0)
    }
}

struct TinkerCopyTests {
    @Test func everyLineHasAPlainCalmAlternative() {
        let lines = TinkerCopy.loadingLines + [
            TinkerCopy.homeGreeting, TinkerCopy.continueHeading, TinkerCopy.comingSoon,
            TinkerCopy.historyEmpty, TinkerCopy.apiKeyMissing, TinkerCopy.apiKeySaved, TinkerCopy.saveFailed,
        ]
        for line in lines {
            #expect(!line.calm.isEmpty)
            #expect(line.calm != line.playful)
            #expect(line.text(calm: true) == line.calm)
            #expect(line.text(calm: false) == line.playful)
        }
    }
}

struct ConfigTests {
    @Test func defaultModelIsOpus() {
        #expect(ClaudeModel.default.rawValue == "claude-opus-5-5")
        #expect(ClaudeModel.allCases.map(\.rawValue).contains("claude-haiku-5-5"))
    }

    @Test func toolRawValuesAreStable() {
        // Stored in HistoryEntry.tool; renaming a case would orphan synced history.
        #expect(ToolKind.allCases.map(\.rawValue) ==
                ["breakdown", "toneRewriter", "toneReader", "brainDump", "estimate", "explainer"])
        #expect(ToolKind.allCases.filter(\.isMVP) == [.breakdown, .toneRewriter, .toneReader])
    }
}
