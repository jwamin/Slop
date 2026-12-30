#if DEBUG
  import FMAssets
  import FMCore
  import FMSim
  import Testing

  @testable import FullMetal

  /// Whole matches on the generated island, with no window, GPU or sound output.
  @MainActor
  struct MatchPlaythroughTests {
    private final class SilentAudio: GameAudio {
      var events: [GameEvent] = []
      func setPaused(_ paused: Bool) {}
      func update(listener: CameraPose, events: [GameEvent]) {
        self.events += events
      }
    }

    @Test func aScriptedPlayerWinsThenLosesByStandingStill() {
      let world = WorldGenerator.makeWorld()
      let input = ScriptedInput()
      let audio = SilentAudio()
      let session = GameSession(
        input: input, simulation: Simulation(level: world.level, seed: 1), audio: audio,
        makeSeed: { 1 })
      var fights = true
      input.script = { [unowned session] duration in
        switch session.state.screen {
        case .title, .ended: InputFrame(menu: [.select])
        case .playing where fights:
          ScriptedPlayer.input(
            snapshot: session.snapshot, camera: session.camera, deltaTime: duration)
        default: InputFrame()
        }
      }

      /// Runs frames until the screen is `screen`, for at most five minutes of game time.
      func run(until screen: AppScreen) -> Bool {
        for _ in 0..<18_000 {
          _ = session.advance(deltaTime: 1.0 / 60.0)
          if session.state.screen == screen { return true }
        }
        return false
      }

      #expect(run(until: .ended(won: true)))
      #expect(session.snapshot.match.wave == 3)
      #expect(audio.events.filter { $0 == .waveStarted(number: 1) }.count == 1)
      #expect(audio.events.contains(.waveCleared(number: 3)))
      #expect(audio.events.contains(.matchWon))
      // The end screen waits for the last blast.
      let destroyed = audio.events.count { if case .enemyDestroyed = $0 { true } else { false } }
      let exploded = audio.events.count { if case .enemyExploded = $0 { true } else { false } }
      #expect(destroyed > 0 && exploded == destroyed)

      fights = false
      // The end screen accepts the restart after its delay.
      #expect(run(until: .playing))
      #expect(session.snapshot.player.health == session.snapshot.player.maximumHealth)
      #expect(run(until: .ended(won: false)))
      #expect(audio.events.contains(.matchLost))
    }
  }
#endif
