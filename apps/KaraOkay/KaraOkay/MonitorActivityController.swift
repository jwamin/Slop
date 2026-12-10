//
//  MonitorActivityController.swift
//  KaraOkay
//

import ActivityKit
import Foundation

/// Owns the Dynamic Island / Lock Screen Live Activity and throttles updates,
/// since ActivityKit budgets how often an activity may be refreshed.
final class MonitorActivityController {
    private var activity: Activity<MonitorAttributes>?
    private var lastState: MonitorAttributes.ContentState?
    private var lastUpdate = Date.distantPast

    private let minimumInterval: TimeInterval = 0.5

    func start(with state: MonitorAttributes.ContentState) {
        guard activity == nil, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activity = try Activity.request(
                attributes: MonitorAttributes(),
                content: ActivityContent(state: state, staleDate: nil)
            )
            lastState = state
            lastUpdate = Date()
        } catch {
            print("Live Activity failed to start: \(error)")
        }
    }

    func update(with state: MonitorAttributes.ContentState) {
        guard let activity else { return }
        let state = Self.quantised(state)
        guard state != lastState, Date().timeIntervalSince(lastUpdate) >= minimumInterval else { return }
        lastState = state
        lastUpdate = Date()
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    func stop() {
        guard let activity else { return }
        self.activity = nil
        lastState = nil
        Task { await activity.end(nil, dismissalPolicy: .immediate) }
    }

    /// Ends every Live Activity for this app, including ones orphaned by an earlier
    /// launch or crash that this controller no longer holds a reference to.
    func endAll() async {
        activity = nil
        lastState = nil
        for orphan in Activity<MonitorAttributes>.activities {
            await orphan.end(nil, dismissalPolicy: .immediate)
        }
    }

    /// Rounds levels to the meter's segment count so we only push visible changes.
    private static func quantised(_ state: MonitorAttributes.ContentState) -> MonitorAttributes.ContentState {
        var state = state
        state.level = (state.level * 12).rounded() / 12
        state.peak = (state.peak * 12).rounded() / 12
        state.gainDB = state.gainDB.rounded()
        return state
    }
}
