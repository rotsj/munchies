/// An exact, deterministic opening independent of the random stream used to pick it.
public struct CravingOpening: Codable, Hashable, Sendable {
    public let stage: CravingStage
    public let seed: UInt64
    public let board: BoardState
    public private(set) var verifiedRoute: [ValidMove]?

    public var verifiedSwaps: Int? { verifiedRoute?.count }

    public init(stage: CravingStage, seed: UInt64) {
        self.stage = stage
        self.seed = seed
        board = CravingBoardSetup.makeBoard(stage: stage, seed: seed)
    }

    /// Screen a handful of seeds using the actual resolver and visible-move hints.
    /// A failed probe may still be solvable with a different series of swaps.
    public static func select(stage: CravingStage, seed: UInt64, excluding previous: UInt64? = nil) -> Self {
        var seeds = SeededRNG(seed: seed)
        var candidateSeed = seed == previous ? seeds.next() : seed
        var closest: [(opening: Self, progress: Double)] = []

        for (batch, count) in [12, 6].enumerated() {
            for _ in 0..<count {
                if candidateSeed == previous { candidateSeed = seeds.next() }
                var opening = Self(stage: stage, seed: candidateSeed)
                var game = CascadeResolver(opening: opening)
                var route: [ValidMove] = []
                while let move = game.suggestedMove() {
                    route.append(move)
                    _ = game.performSwap(from: move.from, to: move.to, awardFinale: false)
                }
                if let attempt = game.stage {
                    if case .cleared = attempt.result {
                        opening.verifiedRoute = route
                        return opening
                    }
                    closest.append((opening, attempt.progressFraction))
                }
                candidateSeed = seeds.next()
            }
            closest.sort { a, b in a.progress == b.progress ? a.opening.seed < b.opening.seed : a.progress > b.progress }
            // Give near-misses on the first wave a deeper probe before drawing more boards.
            if batch == 0 {
                for item in closest.prefix(4) {
                    var opening = item.opening
                    if let route = checkAlternatives(opening) {
                        opening.verifiedRoute = route
                        return opening
                    }
                }
            }
        }
        return closest.first?.opening ?? Self(stage: stage, seed: candidateSeed)
    }

    private static func checkAlternatives(_ opening: Self) -> [ValidMove]? {
        var game = CascadeResolver(opening: opening)
        var route: [ValidMove] = []
        while let attempt = game.stage, attempt.result == nil {
            var best: (move: ValidMove, game: CascadeResolver, value: Double)?
            for move in attempt.rankedMoves(in: game.board).prefix(6) {
                var candidate = game
                _ = candidate.performSwap(from: move.from, to: move.to, awardFinale: false)
                guard let next = candidate.stage else { continue }
                if case .cleared = next.result { return route + [move] }
                guard next.result == nil else { continue }
                let puppyDepth = candidate.board.grid.enumerated().reduce(0) { sum, item in
                    sum + item.element.filter { $0?.kind.isPuppy == true }.count * item.offset
                }
                let value = next.progressFraction * 100 + Double(puppyDepth)
                if value > (best?.value ?? -1) { best = (move, candidate, value) }
            }
            guard let best else { return nil }
            game = best.game
            route.append(best.move)
        }
        return nil
    }
}

/// A settled checkpoint carries both the replayable opening and the live PRNG.
public struct CravingCheckpoint: Codable, Sendable {
    private let version: Int
    public let opening: CravingOpening
    private let game: CascadeResolver
    public let lastCombo: Int

    public init(opening: CravingOpening, game: CascadeResolver, lastCombo: Int = 1) {
        version = 1
        self.opening = opening
        self.game = game
        self.lastCombo = lastCombo
    }

    public func restore() -> CascadeResolver? {
        guard version == 1, let attempt = game.stage, attempt.definition == opening.stage else { return nil }
        let stage = attempt.definition
        guard stage.number > 0, (1...15).contains(stage.difficultyTier), (1...30).contains(stage.moveLimit),
              (1...CravingStage.stagesPerChapter).contains(stage.stageInChapter),
              (1...3).contains(stage.goals.count), stage.goals == attempt.objectives.map(\.goal),
              attempt.objectives.allSatisfy({ (1...512).contains($0.goal.target) && (0...$0.goal.target).contains($0.progress) }),
              attempt.hasValidObjectiveState,
              (0...stage.moveLimit).contains(attempt.movesRemaining),
              game.stats.movesMade == stage.moveLimit - attempt.movesRemaining,
              game.stats.tier == stage.difficultyTier, game.stats.score >= 0,
              (0...DifficultyConfig.maxEmergencyShuffles).contains(game.stats.availableShuffles),
              game.movesSinceLastSnore >= 0, game.nextPuppyScoreThreshold > 0,
              (1...12).contains(lastCombo), game.isGameOver == (attempt.result != nil),
              opening.board.isCheckpointGrid, opening.board.findMatches().isEmpty,
              game.board.isCheckpointGrid else { return nil }
        switch attempt.result {
        case .cleared(let stars, let bonus):
            guard (1...3).contains(stars), bonus == attempt.movesRemaining,
                  attempt.objectives.allSatisfy({ $0.remaining == 0 }) else { return nil }
        case .outOfSwaps:
            guard attempt.movesRemaining == 0 else { return nil }
        case .blocked(let reason):
            guard game.gameOverReason == reason else { return nil }
        case nil:
            guard attempt.movesRemaining > 0, game.gameOverReason == nil,
                  game.board.findMatches().isEmpty,
                  !MoveValidator.findAllValidMoves(in: game.board).isEmpty else { return nil }
        }
        return game
    }
}

private extension BoardState {
    var isCheckpointGrid: Bool {
        guard grid.count == Self.rows, grid.allSatisfy({ $0.count == Self.cols }) else { return false }
        let tiles = grid.flatMap { $0.compactMap { $0 } }
        return tiles.count == Self.rows * Self.cols && nextTileId < Int.max && nextSnoreOrder > 0 && nextSnoreOrder < Int.max
            && Set(tiles.map(\.id)).count == tiles.count
            && tiles.allSatisfy { $0.id > 0 && $0.id < nextTileId }
            && tiles.compactMap(\.snore).allSatisfy { (1...2).contains($0.hitsRemaining) && $0.spawnedOrder < nextSnoreOrder }
    }
}
