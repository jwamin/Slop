//
//  MonitorAttributes.swift
//  KaraOkay
//
//  NOTE: Keep this file identical to KaraOkayLive/MonitorAttributes.swift.
//  ActivityKit matches the app's and the extension's types by name + Codable shape.
//

import ActivityKit
import Foundation

nonisolated struct MonitorAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        /// Normalised output level, 0...1 (maps -60 dBFS...0 dBFS).
        var level: Double
        /// Slowly-decaying peak, 0...1.
        var peak: Double
        /// True if the signal has recently hit full scale.
        var isClipping: Bool
        /// Input gain in dB.
        var gainDB: Double
        /// True when the mic is metered but not routed to the output.
        var isMuted: Bool
    }

    var title: String = "Mic Monitor"
}
