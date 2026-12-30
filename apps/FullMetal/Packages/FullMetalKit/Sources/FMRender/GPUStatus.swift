#if !targetEnvironment(simulator)
  import Foundation
  import Metal
  import Synchronization

  /// Collects commit feedback, which Metal delivers on its own queue.
  final class GPUStatus: Sendable {
    private let pending = DispatchGroup()
    private let failure = Mutex<String?>(nil)

    var errorDescription: String? { failure.withLock { $0 } }

    /// Options for one commit that report its outcome here.
    func makeCommitOptions() -> MTL4CommitOptions {
      let options = MTL4CommitOptions()
      pending.enter()
      options.addFeedbackHandler { [self] feedback in
        if let error = feedback.error {
          failure.withLock { $0 = $0 ?? error.localizedDescription }
        }
        pending.leave()
      }
      return options
    }

    /// Waits for the feedback of every commit made so far.
    func wait(timeout: TimeInterval) -> Bool {
      pending.wait(timeout: .now() + timeout) == .success
    }
  }
#endif
