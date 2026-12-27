#if DEBUG
  import FMAssets
  import FMCore
  import Testing
  import simd

  @testable import FMSim

  /// The simulation's own navigation on the generated island.
  struct IslandPathTests {
    @Test func everySpawnHasAPathToThePlayerWhereverTheyStand() {
      let level = WorldGenerator.makeWorld().level
      let world = CollisionWorld(level: level)
      var navigation = NavigationGrid(world: world)
      // The start, the pond plaza, the garden, the concourse on two sides and the far beach.
      let places = [
        SIMD2(level.playerSpawn.position.x, level.playerSpawn.position.z), SIMD2(0, 45),
        SIMD2(30, 90), SIMD2(69.6, 60), SIMD2(-20, 126.5), SIMD2(0, 160),
      ]
      for place in places {
        let goal = SIMD3(place.x, world.ground(place, feet: level.playerSpawn.position.y), place.y)
        navigation.setGoal(goal, attackRange: 1.5, world: world)
        for spawn in level.enemySpawns {
          let from = spawn.position
          let feet = world.ground(SIMD2(from.x, from.z), feet: from.y)
          #expect(
            navigation.pathSteps(from: SIMD3(from.x, feet, from.z)) != nil,
            "no path from \(from) to \(place)")
        }
      }
    }
  }
#endif
