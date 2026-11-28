import XCTest
@testable import Engine

final class CravingTrailTests: XCTestCase {
    private enum Assignment: Hashable {
        case simultaneous(Set<CravingGoal>)
        case relay([CravingGoal])

        init(_ stage: CravingStage) {
            let goals = stage.goals.map { goal -> CravingGoal in
                switch goal {
                case .snacks(let kind, _): .snacks(kind, 1)
                case .favorites: .favorites(1)
                case .puppies: .puppies(1)
                case .snores: .snores(1)
                case .specials(let kind, _): .specials(kind, 1)
                case .make(let kind, _): .make(kind, 1)
                case .cascades(let depth, _): .cascades(depth: depth, count: 1)
                case .order(let kind, let rule, _): .order(kind, rule, 1)
                case .bigTurns: .bigTurns(1)
                case .sweep, .combine: goal
                }
            }
            self = stage.isRelay ? .relay(goals) : .simultaneous(Set(goals))
        }
    }

    func testLongTrailDoesNotDealTheSameAssignmentAgain() {
        let seeds: [UInt64] = [1, 2, 3, 4, 42, 2026]
        let afterTutorial = (6...1256).filter { $0 != 9 }
        var first300AcrossSaves: Set<Assignment> = []
        for seed in seeds {
            let assignments = afterTutorial.map { Assignment(CravingStage(number: $0, trailSeed: seed)) }
            XCTAssertEqual(Set(assignments).count, 1250, "Trail seed \(seed)")
            first300AcrossSaves.formUnion(assignments.prefix(300))
        }
        XCTAssertGreaterThanOrEqual(first300AcrossSaves.count, 1720, "Six fresh Trails should rarely overlap")
        XCTAssertEqual(CravingStage(number: 5_000_000, trailSeed: 4), CravingStage(number: 5_000_000, trailSeed: 4))
        XCTAssertNotEqual(CravingStage(number: 6, trailSeed: 1).goals, CravingStage(number: 6, trailSeed: 2).goals)
    }

    func testOrderRulesDistinguishLinesBlastsWavesAndBoardZones() throws {
        var board = BoardState()
        for cell in [GridPos(row: 4, col: 3), GridPos(row: 4, col: 4), GridPos(row: 4, col: 5),
                     GridPos(row: 5, col: 3), GridPos(row: 6, col: 3)] {
            board[cell] = board.makeTile(kind: .standard(.bigMac))
        }
        let group = try XCTUnwrap(board.findMatches().first)
        let opening = CravingClearSource.match(.init(group: group, depth: 1))
        let cascade = CravingClearSource.match(.init(group: group, depth: 2))
        let corner = GridPos(row: 4, col: 3)
        let across = GridPos(row: 4, col: 5)
        let down = GridPos(row: 6, col: 3)
        XCTAssertTrue(CravingOrderRule.horizontal.accepts(opening, at: corner))
        XCTAssertTrue(CravingOrderRule.vertical.accepts(opening, at: corner))
        XCTAssertFalse(CravingOrderRule.vertical.accepts(opening, at: across))
        XCTAssertFalse(CravingOrderRule.horizontal.accepts(opening, at: down))
        XCTAssertFalse(CravingOrderRule.horizontal.accepts(.blast, at: across))
        XCTAssertTrue(CravingOrderRule.large.accepts(opening, at: down))
        XCTAssertTrue(CravingOrderRule.matches.accepts(cascade, at: down))
        XCTAssertFalse(CravingOrderRule.matches.accepts(.blast, at: down))
        XCTAssertFalse(CravingOrderRule.blasts.accepts(cascade, at: down))
        XCTAssertTrue(CravingOrderRule.blasts.accepts(.blast, at: down))
        XCTAssertTrue(CravingOrderRule.cascades.accepts(cascade, at: down))
        XCTAssertFalse(CravingOrderRule.cascades.accepts(opening, at: down))
        XCTAssertFalse(CravingOrderRule.opening.accepts(cascade, at: down))
        XCTAssertTrue(CravingOrderRule.opening.accepts(opening, at: down))
        XCTAssertTrue(CravingOrderRule.left.accepts(.blast, at: corner))
        XCTAssertTrue(CravingOrderRule.right.accepts(opening, at: across))
        XCTAssertFalse(CravingOrderRule.top.accepts(opening, at: corner))
        XCTAssertFalse(CravingOrderRule.bottom.accepts(opening, at: corner))
        XCTAssertTrue(CravingOrderRule.top.accepts(.blast, at: GridPos(row: 3, col: 3)))
        XCTAssertTrue(CravingOrderRule.bottom.accepts(.blast, at: GridPos(row: 5, col: 3)))
        XCTAssertTrue(CravingOrderRule.edges.accepts(.blast, at: GridPos(row: 4, col: 7)))
        XCTAssertFalse(CravingOrderRule.edges.accepts(.blast, at: across))
        XCTAssertTrue(CravingOrderRule.center.accepts(opening, at: across))
        XCTAssertFalse(CravingOrderRule.center.accepts(opening, at: down))
    }

    func testMarksCountBySquareOnceAndRespectTheirClearRule() throws {
        for matchesOnly in [true, false] {
            let stage = try XCTUnwrap((6...100).map { CravingStage(number: $0) }.first { stage in
                !stage.isRelay && stage.goals.contains { if case .sweep(_, matchesOnly) = $0 { true } else { false } }
            })
            var attempt = CravingAttempt(stage)
            let marks = attempt.markedCells
            let cell = try XCTUnwrap(marks.first)
            let elsewhere = try XCTUnwrap((0..<BoardState.rows).flatMap { row in
                (0..<BoardState.cols).map { GridPos(row: row, col: $0) }
            }.first { !marks.contains($0) })
            let group = MatchGroup(kind: .cupcake, positions: [cell], maxHorizontalRun: 3, maxVerticalRun: 0, intersection: nil)
            let match = CravingClearSource.match(.init(group: group, depth: 1))
            attempt.collect(.cupcake, at: elsewhere, via: match)
            XCTAssertEqual(attempt.markedCells, marks)
            attempt.collect(.cupcake, at: cell, via: .blast)
            XCTAssertEqual(attempt.markedCells.count, marks.count - (matchesOnly ? 0 : 1))
            attempt.collect(.cupcake, at: cell, via: match)
            attempt.collect(.bigMac, at: cell, via: match)
            XCTAssertEqual(attempt.markedCells, Array(marks.dropFirst()))
            XCTAssertTrue(attempt.hasValidObjectiveState)
        }
    }

    func testRelayOpensOnlyOnTheNextSwapAndSurvivesACheckpoint() throws {
        let stage = try XCTUnwrap(stride(from: 10, through: 100, by: 5).map { CravingStage(number: $0) }.first {
            if case .sweep = $0.goals.last { true } else { false }
        })
        let opening = CravingOpening.select(stage: stage, seed: 41)
        var game = CascadeResolver(opening: opening)
        let route = try XCTUnwrap(opening.verifiedRoute)
        XCTAssertTrue(game.stage?.isQueued(1) == true)
        XCTAssertEqual(game.stage?.markedCells, [])
        var remainingSteps = route[...]
        while game.stage?.isQueued(1) == true, let move = remainingSteps.popFirst() {
            _ = game.performSwap(from: move.from, to: move.to, awardFinale: false)
        }
        let attempt = try XCTUnwrap(game.stage)
        XCTAssertFalse(attempt.isQueued(1))
        XCTAssertEqual(attempt.objectives[1].progress, 0)
        XCTAssertEqual(attempt.markedCells.count, stage.goals[1].target)
        let data = try JSONEncoder().encode(CravingCheckpoint(opening: opening, game: game))
        let saved = try JSONDecoder().decode(CravingCheckpoint.self, from: data)
        var restored = try XCTUnwrap(saved.restore())
        XCTAssertEqual(restored.stage, attempt)
        for move in remainingSteps { _ = restored.performSwap(from: move.from, to: move.to, awardFinale: false) }
        guard case .cleared = restored.stage?.result else { return XCTFail("Relay route must still win after a restore") }
        XCTAssertEqual(restored.stage?.markedCells, [])
    }

    func testNamedCombinationsRequireTheExactPair() throws {
        let stages = (6...500).map { CravingStage(number: $0) }
        for pair in CravingPair.allCases {
            let definition = try XCTUnwrap(stages.first { $0.goals.contains(.combine(pair)) })
            var game = CascadeResolver(stage: definition, seed: 3)
            var attempt = try XCTUnwrap(game.stage)
            let index = try XCTUnwrap(definition.goals.firstIndex(of: .combine(pair)))
            let move = try XCTUnwrap(MoveValidator.findAllValidMoves(in: game.board).first {
                pair.matches(game.board[$0.from]?.special, game.board[$0.to]?.special)
            })
            let wrongPair = try XCTUnwrap(CravingPair.allCases.first { $0 != pair })
            attempt.finishSwap([.specialTriggered(kind: wrongPair.activation, origin: move.from, affectedPositions: [], pointsAwarded: 0)], blocked: nil)
            XCTAssertEqual(attempt.objectives[index].progress, 0)
            let steps = game.performSwap(from: move.from, to: move.to, awardFinale: false)
            XCTAssertTrue(steps.contains { if case .specialTriggered(pair.activation, _, _, _) = $0 { true } else { false } })
            XCTAssertEqual(game.stage?.objectives[index].progress, 1)
        }
    }

    func testDifferentAssignmentsSuggestDifferentMovesOnTheSameTier13Board() {
        let board = CascadeResolver(seed: 42, startingTier: 13).board
        let moves = (1...12).compactMap { seed in
            CravingAttempt(CravingStage(number: 50, trailSeed: UInt64(seed))).rankedMoves(in: board).first
        }
        XCTAssertGreaterThanOrEqual(Set(moves).count, 3)
        XCTAssertTrue(moves.allSatisfy { MoveValidator.isValidSwap(from: $0.from, to: $0.to, in: board) })
    }

    func testLaterTrailMixesGoalsAndGivesEveryStageALargerBudget() throws {
        let later = (6...125).map { CravingStage(number: $0) }
        XCTAssertTrue((1...125).allSatisfy { CravingStage(number: $0).moveLimit >= 12 })
        XCTAssertTrue(later.contains { stage in
            stage.goals.contains { if case .cascades = $0 { true } else { false } }
        })
        XCTAssertTrue(later.contains { stage in
            stage.goals.contains { if case .make = $0 { true } else { false } }
        })
        let puppyStage = try XCTUnwrap(later.first { $0.goals.contains(.puppies(1)) })
        for seed in 1...8 {
            let game = CascadeResolver(stage: puppyStage, seed: UInt64(seed))
            let row = try XCTUnwrap(game.board.grid.firstIndex { row in row.contains { $0?.kind.isPuppy == true } })
            XCTAssertTrue((3...5).contains(row), "A later puppy should have several rows to travel")
        }
    }

    func testCheckpointRoundTripResumesTheIdenticalNextSwapAndCanReplayTheOpening() throws {
        let opening = CravingOpening(stage: CravingStage(number: 2), seed: 42)
        var original = CascadeResolver(opening: opening)
        _ = original.triggerEmergencyShuffle()
        let move = try XCTUnwrap(original.suggestedMove())
        _ = original.performSwap(from: move.from, to: move.to)

        let saved = CravingCheckpoint(opening: opening, game: original)
        let data = try JSONEncoder().encode(saved)
        let decoded = try JSONDecoder().decode(CravingCheckpoint.self, from: data)
        var restored = try XCTUnwrap(decoded.restore())
        XCTAssertEqual(restored.board.grid, original.board.grid)
        XCTAssertEqual(restored.stats, original.stats)
        XCTAssertEqual(restored.stage, original.stage)
        let next = try XCTUnwrap(original.suggestedMove())
        XCTAssertEqual(restored.performSwap(from: next.from, to: next.to), original.performSwap(from: next.from, to: next.to))
        XCTAssertEqual(restored.board.grid, original.board.grid)
        XCTAssertEqual(restored.stats, original.stats)

        let retry = CascadeResolver(opening: decoded.opening)
        XCTAssertEqual(retry.board.grid, opening.board.grid)
        XCTAssertEqual(retry.stats.movesMade, 0)
        var malformed = restored
        malformed.board.grid = []
        XCTAssertNil(CravingCheckpoint(opening: opening, game: malformed).restore())
    }

    func testTheTrailLoopsWithoutLosingItsStageNumberOrChapterFinales() {
        let first = CravingStage(number: 1)
        let encore = CravingStage(number: 21)
        XCTAssertEqual(first.stageInChapter, 1)
        XCTAssertEqual(encore.number, 21)
        XCTAssertEqual(encore.stageInChapter, 1)
        XCTAssertEqual(encore.chapterTheme, first.chapterTheme)
        XCTAssertEqual(encore.encore, 1)
        XCTAssertEqual(CravingStage(number: 5).goals.count, 2)
        XCTAssertTrue(CravingStage(number: 35).isFinale)
        XCTAssertEqual(CravingStage(number: 4).spotlight, .cupcake)
        XCTAssertEqual(CravingStage(number: 9).spotlight, .teido)
        XCTAssertEqual(CravingStage(number: 1_000_000).number, 1_000_000)
    }

    func testEveryKindOfStageStartsPlayableAndIsRepeatable() {
        for number in [1, 2, 3, 4, 5, 9, 10, 15, 20, 60, 101, 1_000_000] {
            for seed in [1, 42, 127] as [UInt64] {
                let game = CascadeResolver(stage: CravingStage(number: number), seed: seed)
                let retry = CascadeResolver(stage: CravingStage(number: number), seed: seed)
                XCTAssertTrue(game.board.findMatches().isEmpty, "Stage \(number) seed \(seed)")
                XCTAssertGreaterThanOrEqual(MoveValidator.findAllValidMoves(in: game.board).count, 3)
                XCTAssertEqual(game.board.grid, retry.board.grid)
            }
        }
    }

    func testScreenedOpeningsHaveReplayableRoutesFromDifferentSeeds() throws {
        let earlierSeeds: [(Int, UInt64, UInt64)] = [
            (1, 42, 42), (6, 42, 2), (17, 42, 8), (27, 42, 17), (40, 42, 22),
            (65, 42, 9), (67, 42, 10), (67, 42, 15),
            (51, 3, 9_977_033_409_070_638_778), (157, 1, 13_993_870_860_149_195_268)
        ]
        for (number, trailSeed, boardSeed) in earlierSeeds {
            let stage = CravingStage(number: number, trailSeed: trailSeed)
            let opening = CravingOpening.select(stage: stage, seed: boardSeed)
            let route = try XCTUnwrap(opening.verifiedRoute, "Craving \(number), Trail \(trailSeed), board \(boardSeed)")
            XCTAssertTrue((1...stage.moveLimit).contains(route.count))
            var game = CascadeResolver(opening: opening)
            for move in route {
                XCTAssertTrue(MoveValidator.isValidSwap(from: move.from, to: move.to, in: game.board))
                _ = game.performSwap(from: move.from, to: move.to)
            }
            guard case .cleared = game.stage?.result else { return XCTFail("Route did not clear Craving \(number)") }
            XCTAssertEqual(game.stats.movesMade, route.count)
        }
        let stage = CravingStage(number: 6)
        let first = CravingOpening.select(stage: stage, seed: 42)
        let second = CravingOpening.select(stage: stage, seed: first.seed, excluding: first.seed)
        XCTAssertNotEqual(first.seed, second.seed)
        XCTAssertNotEqual(first.board.grid, second.board.grid)
        XCTAssertEqual(first.stage, second.stage)
    }

    func testFailedSwapsAndEmergencyShuffleLeaveTheStageBudgetAlone() throws {
        var game = CascadeResolver(stage: CravingStage(number: 1), seed: 42)
        let initial = try XCTUnwrap(game.stage)
        let move = try XCTUnwrap(MoveValidator.findBestHint(in: game.board))
        _ = game.performSwap(from: move.from, to: move.from)
        XCTAssertEqual(game.stage, initial)
        XCTAssertFalse(game.triggerEmergencyShuffle().isEmpty)
        XCTAssertEqual(game.stage, initial)

        let good = try XCTUnwrap(MoveValidator.findBestHint(in: game.board))
        _ = game.performSwap(from: good.from, to: good.to)
        XCTAssertEqual(game.stage?.movesRemaining, initial.movesRemaining - 1)
    }

    func testTheFirstRescueHasTwoOpeningSolutionsAndAnObjectiveAwareHint() throws {
        for seed in 1...16 {
            var game = CascadeResolver(stage: CravingStage(number: 3), seed: UInt64(seed))
            let bottom = BoardState.rows - 1
            let column = try XCTUnwrap((0..<BoardState.cols).first { game.board[bottom - 1, $0]?.kind.isPuppy == true })
            let puppy = GridPos(row: bottom - 1, col: column)
            let beneath = GridPos(row: bottom, col: column)
            let exits = MoveValidator.findAllValidMoves(in: game.board).filter { move in
                guard move.from != puppy && move.to != puppy else { return false }
                var swapped = game.board
                swapped.swapTiles(at: move.from, and: move.to)
                return swapped.findMatches().contains { $0.positions.contains(beneath) }
            }
            XCTAssertGreaterThanOrEqual(exits.count, 2)
            let hint = try XCTUnwrap(game.suggestedMove())
            _ = game.performSwap(from: hint.from, to: hint.to)
            guard case .cleared = game.stage?.result else { return XCTFail("The first puppy should be reachable on seed \(seed)") }
        }
    }

    func testFinalesRequireBothGoalsAndCompletionWinsOnTheFinalSwap() {
        let definition = CravingStage(number: 5)
        var attempt = CravingAttempt(definition)
        for _ in 0..<definition.moveLimit { attempt.spendSwap() }
        let at = GridPos(row: 2, col: 2)
        for _ in 0..<(definition.goals[0].target + 3) { attempt.collect(.biltemaCombo, at: at, via: .blast) }
        XCTAssertEqual(attempt.objectives[0].progress, definition.goals[0].target)

        let popped = BoardStep.snorePopped(at: at, pointsAwarded: 0)
        var nearMiss = attempt
        nearMiss.finishSwap([popped, popped], blocked: nil)
        XCTAssertEqual(nearMiss.result, .outOfSwaps)
        XCTAssertEqual(nearMiss.objectives[1].remaining, 1)
        attempt.finishSwap([popped, popped, popped], blocked: nil)
        XCTAssertEqual(attempt.result, .cleared(stars: 1, bonusMoves: 0))
    }

    func testStageSpotlightsReuseThePuppyCadenceAndPadThaiRules() {
        let cupcakeStage = CravingStage(number: 4)
        let cupcake = CascadeResolver(stage: cupcakeStage, seed: 6)
        XCTAssertEqual(cupcake.currentConfig.surge, .cupcake)
        XCTAssertLessThan(cupcake.currentConfig.basePuppyPointInterval, DifficultyConfig.forTier(cupcake.stats.tier).basePuppyPointInterval)
        var attempt = CravingAttempt(cupcakeStage)
        let at = GridPos(row: 0, col: 0)
        attempt.collect(.cupcake, at: at, via: .blast)
        attempt.collect(.bigMac, at: at, via: .blast)
        attempt.collect(.partillePoke, at: at, via: .blast)
        XCTAssertEqual(attempt.objectives[0].progress, 4)

        let teido = CascadeResolver(stage: CravingStage(number: 9), seed: 6)
        XCTAssertEqual(teido.currentConfig.surge, .teido)
        XCTAssertTrue(teido.board.grid.joined().contains { $0?.kind.isPadThai == true })
    }

    func testCollectionBiasIncreasesOnlyForAClutchOpportunity() throws {
        var attempt = CravingAttempt(CravingStage(number: 1))
        let normal = try XCTUnwrap(attempt.refillBias)
        XCTAssertEqual(normal.kind, .biltemaCombo)
        while attempt.movesRemaining > 3 { attempt.spendSwap() }
        XCTAssertEqual(attempt.refillBias?.extraWeight, normal.extraWeight)
        let at = GridPos(row: 0, col: 0)
        for _ in 0..<8 { attempt.collect(.biltemaCombo, at: at, via: .blast) }
        XCTAssertGreaterThan(try XCTUnwrap(attempt.refillBias).extraWeight, normal.extraWeight)
        for _ in 0..<7 { attempt.collect(.biltemaCombo, at: at, via: .blast) }
        XCTAssertNil(attempt.refillBias)
    }

    func testUnusedSwapsEachLandAndDetonateAPowerUpWithoutAffectingTheBudget() throws {
        var game = CascadeResolver(stage: CravingStage(number: 3), seed: 42)
        let hint = try XCTUnwrap(game.suggestedMove())
        let steps = game.performSwap(from: hint.from, to: hint.to)
        let attempt = try XCTUnwrap(game.stage)
        guard case .cleared(let stars, let bonus) = attempt.result else { return XCTFail("Expected a clear") }
        XCTAssertEqual(stars, 3)
        XCTAssertEqual(bonus, attempt.definition.moveLimit - 1)
        XCTAssertEqual(game.stats.movesMade, 1)
        let event = try XCTUnwrap(steps.firstIndex { if case .stageFinale = $0 { true } else { false } })
        guard case .stageFinale(let placements) = steps[event] else { return XCTFail("Expected finale placements") }
        XCTAssertEqual(placements.count, bonus)
        XCTAssertEqual(Set(placements.map(\.at)).count, bonus)
        let chain = steps.dropFirst(event + 1).prefix { if case .gravityApplied = $0 { false } else { true } }
        let detonations = chain.compactMap { step -> GridPos? in
            if case .specialTriggered(_, let origin, _, _) = step { return origin }
            return nil
        }
        for placement in placements {
            XCTAssertTrue(placement.tile.special.isSpecial)
            XCTAssertEqual(detonations.filter { $0 == placement.at }.count, 1)
        }
        let points = steps.reduce(0) { score, step in
            switch step {
            case .matchCleared(_, _, let amount, _), .specialTriggered(_, _, _, let amount),
                 .snorePopped(_, let amount), .puppyRescued(_, _, let amount): score + amount
            default: score
            }
        }
        XCTAssertEqual(game.stats.score, points)
        XCTAssertTrue(game.board.findMatches().isEmpty)
        XCTAssertTrue(game.board.grid.joined().allSatisfy { $0 != nil })
        XCTAssertTrue(game.isGameOver)
        XCTAssertTrue(game.performSwap(from: hint.from, to: hint.to).isEmpty)
    }
}
