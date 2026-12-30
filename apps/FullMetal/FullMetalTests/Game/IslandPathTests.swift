#if DEBUG
  @testable import FMAssets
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
        expectPaths(to: goal, level: level, world: world, navigation: &navigation)
      }
    }

    @Test func everySpawnHasAPathToThePlayerUpstairsAndOnTheStairs() {
      let level = WorldGenerator.makeWorld().level
      let world = CollisionWorld(level: level)
      var navigation = NavigationGrid(world: world)
      // Where enemies appear on the two upper floors and the roof.
      let upstairs = level.enemySpawns.map(\.position).filter { $0.y > Layout.floorY + 1 }
      #expect(Set(upstairs.map(\.y)) == Set((1...3).map { Layout.levelHeight($0) }))
      // Halfway up every flight.
      let stairs = Layout.quarters.flatMap { turn in
        Circulation.flights.map { flight in
          Circulation.point(
            turn, (flight.bottom + flight.top) / 2,
            (flight.v.lowerBound + flight.v.upperBound) / 2,
            (Layout.levelHeight(flight.from) + Layout.levelHeight(flight.from + 1)) / 2)
        }
      }
      for place in upstairs + stairs {
        let feet = world.ground(SIMD2(place.x, place.z), feet: place.y)
        #expect(abs(feet - place.y) < 0.05, "nothing to stand on at \(place)")
        expectPaths(
          to: SIMD3(place.x, feet, place.z), level: level, world: world, navigation: &navigation)
      }
    }

    @Test func everySpawnHasAPathToThePlayerInEveryWingOfEveryFloorAndTheRoof() {
      let level = WorldGenerator.makeWorld().level
      let world = CollisionWorld(level: level)
      var navigation = NavigationGrid(world: world)
      // The middle of each wing, between two atria, on all four levels.
      for quarter in Layout.quarters {
        for floor in 0...3 {
          let place = Layout.ring(quarter + .pi / 4, 71, Layout.levelHeight(floor))
          let feet = world.ground(SIMD2(place.x, place.z), feet: place.y)
          #expect(abs(feet - place.y) < 0.05, "nothing to stand on at \(place)")
          expectPaths(
            to: SIMD3(place.x, feet, place.z), level: level, world: world,
            navigation: &navigation)
        }
      }
    }

    private func expectPaths(
      to goal: SIMD3<Float>, level: LevelData, world: CollisionWorld,
      navigation: inout NavigationGrid
    ) {
      navigation.setGoal(goal, attackRange: 1.5, world: world)
      for spawn in level.enemySpawns {
        let from = spawn.position
        let feet = world.ground(SIMD2(from.x, from.z), feet: from.y)
        #expect(
          navigation.pathSteps(from: SIMD3(from.x, feet, from.z)) != nil,
          "no path from \(from) to \(goal)")
      }
    }
  }
#endif
