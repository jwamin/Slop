#if DEBUG
  @testable import FMAssets
  import FMCore
  import Testing
  import simd

  @testable import FMSim

  /// The way up the generated building, on foot.
  struct RoofTests {
    @Test func aScriptedPlayerClimbsToTheRoofAndIsAttackedThere() {
      let level = WorldGenerator.makeWorld().level
      let world = CollisionWorld(level: level)
      var navigation = NavigationGrid(world: world)
      let roof = Layout.levelHeight(3)
      // The middle of a wing of the roof.
      let goal = Layout.ring(.pi / 4, 71, roof)
      navigation.setGoal(goal, attackRange: 1, world: world)

      var tunables = SimulationTunables()
      // Only the way up is at stake, not the fight.
      tunables.playerHealth = 100_000
      var simulation = Simulation(level: level, seed: 1, tunables: tunables)

      var floorsStoodOn: Set<Int> = []
      var arrived = false
      // Three minutes of game time, at most.
      for _ in 0..<10_800 {
        let player = simulation.snapshot.player
        if !player.isAirborne,
          let floor = (0...3).first(where: {
            abs(player.position.y - Layout.levelHeight($0)) < 0.05
          })
        {
          floorsStoodOn.insert(floor)
        }
        let left = SIMD2(goal.x - player.position.x, goal.z - player.position.z)
        if abs(player.position.y - roof) < 0.05, simd_length(left) < 2 {
          arrived = true
          break
        }
        var input = InputFrame()
        if let next = navigation.waypoint(from: player.position, world: world) {
          let offset = SIMD3(next.x - player.position.x, 0, next.y - player.position.z)
          input.look.x = wrapAngle(Look.yaw(facing: offset) - player.yaw)
          input.move = SIMD2(0, 1)
        }
        _ = simulation.step(input)
      }
      #expect(arrived, "stopped at \(simulation.snapshot.player.position)")
      #expect(floorsStoodOn == [0, 1, 2, 3])

      var attackedFrom: SIMD3<Float>?
      for _ in 0..<5_400 where attackedFrom == nil {
        for case .playerDamaged(_, let source) in simulation.step(InputFrame()) {
          if abs(simulation.snapshot.player.position.y - roof) < 0.05,
            abs(source.y - roof) < 0.05
          {
            attackedFrom = source
          }
        }
      }
      #expect(attackedFrom != nil, "nobody attacked on the roof")
    }
  }
#endif
