public enum CravingSpecial: String, Codable, Hashable, Sendable {
    case rockets, bombs, swirls, combinations, padThai

    func counts(_ activation: SpecialActivationKind) -> Bool {
        switch (self, activation) {
        case (.rockets, .korvRocketHorizontal), (.rockets, .korvRocketVertical),
             (.rockets, .rocketPlusRocket), (.rockets, .rocketPlusBomb), (.rockets, .swirlPlusRocket),
             (.bombs, .fiestaBomb), (.bombs, .bombPlusBomb), (.bombs, .rocketPlusBomb), (.bombs, .swirlPlusBomb),
             (.swirls, .goldenSwirl), (.swirls, .swirlPlusRocket), (.swirls, .swirlPlusBomb), (.swirls, .swirlPlusSwirl),
             (.padThai, .padThaiCross),
             (.combinations, .rocketPlusRocket), (.combinations, .rocketPlusBomb), (.combinations, .bombPlusBomb),
             (.combinations, .swirlPlusRocket), (.combinations, .swirlPlusBomb), (.combinations, .swirlPlusSwirl):
            true
        default:
            false
        }
    }
}

public enum CravingGoal: Codable, Hashable, Sendable {
    public static let bigTurnMinimum = 12
    case snacks(StandardTileKind, Int)
    case favorites(Int)
    case puppies(Int)
    case snores(Int)
    case specials(CravingSpecial, Int)
    case make(CravingSpecial, Int)
    case cascades(depth: Int, count: Int)
    case order(StandardTileKind, CravingOrderRule, Int)
    case sweep([GridPos], matchesOnly: Bool)
    case combine(CravingPair)
    case bigTurns(Int)

    public var target: Int {
        switch self {
        case .snacks(_, let target), .favorites(let target), .puppies(let target),
             .snores(let target), .specials(_, let target), .make(_, let target),
             .cascades(_, let target), .order(_, _, let target), .bigTurns(let target): target
        case .sweep(let cells, _): cells.count
        case .combine: 1
        }
    }

    func collectionCredit(_ kind: StandardTileKind, at cell: GridPos, via source: CravingClearSource) -> Int {
        switch self {
        case .snacks(let targetKind, _) where targetKind == kind: 1
        case .order(let targetKind, let rule, _) where targetKind == kind && rule.accepts(source, at: cell): 1
        case .favorites where kind == .cupcake || kind == .bigMac: 2
        default: 0
        }
    }
}

/// The stage number sets the chapter and pacing. The Trail seed deals the assignment.
public struct CravingStage: Codable, Hashable, Sendable {
    public static let stagesPerChapter = 5

    public let number: Int
    public let chapterTheme: String
    public let chapterSnack: StandardTileKind
    public let encore: Int
    public let stageInChapter: Int
    public let difficultyTier: Int
    public let moveLimit: Int
    public let goals: [CravingGoal]
    public let spotlight: CravingSurge
    private let orderedGoals: Bool?

    public var isFinale: Bool { stageInChapter == Self.stagesPerChapter }
    public var isRelay: Bool { orderedGoals == true }
    var puppyStartRow: Int { number == 3 ? BoardState.rows - 2 : (difficultyTier < 8 ? 5 : 4) }

    public init(number: Int, trailSeed: UInt64 = 42) {
        self.number = max(1, number)
        let index = self.number - 1
        let chapter = index / Self.stagesPerChapter
        let themes: [(String, StandardTileKind)] = [
            ("Biltema Run", .biltemaCombo), ("Hermanos Taco Night", .hermanosTaco),
            ("Partille Poke Date", .partillePoke), ("PS5 After Dark", .teido)
        ]
        let themeIndex = chapter % themes.count
        let (theme, snack) = themes[themeIndex]
        chapterTheme = theme
        chapterSnack = snack
        encore = chapter / themes.count
        stageInChapter = index % Self.stagesPerChapter + 1
        difficultyTier = 1 + min(14, index / 4)
        let plan = CravingPlans.plan(index: index, chapter: chapter, slot: stageInChapter, seed: trailSeed)
        moveLimit = plan.moves
        goals = plan.goals
        spotlight = plan.spotlight
        orderedGoals = plan.relay ? true : nil
    }
}

public enum CravingStageResult: Codable, Hashable, Sendable {
    case cleared(stars: Int, bonusMoves: Int)
    case outOfSwaps
    case blocked(GameOverReason)
}

public struct CravingObjective: Codable, Hashable, Sendable {
    public let goal: CravingGoal
    public private(set) var progress = 0

    public var remaining: Int { goal.target - progress }

    mutating func add(_ amount: Int) {
        progress += min(remaining, amount)
    }
}

public struct CravingAttempt: Codable, Hashable, Sendable {
    public let definition: CravingStage
    public private(set) var movesRemaining: Int
    public private(set) var objectives: [CravingObjective]
    public private(set) var result: CravingStageResult?
    private var activeLeg: Int?
    private var unclearedMarks: [GridPos]?

    public var relayLeg: Int? { activeLeg.map { min($0, objectives.count - 1) } }

    public var markedCells: [GridPos] {
        guard objectives.indices.contains(where: { index in
            if case .sweep = objectives[index].goal { return isActive(index) }
            return false
        }) else { return [] }
        return unclearedMarks ?? []
    }

    public func isQueued(_ index: Int) -> Bool {
        activeLeg.map { index > $0 } ?? false
    }

    private func isActive(_ index: Int) -> Bool {
        activeLeg.map { index == $0 } ?? true
    }

    var hasValidObjectiveState: Bool {
        if definition.isRelay {
            guard (2...3).contains(definition.goals.count),
                  activeLeg == (objectives.firstIndex(where: { $0.remaining > 0 }) ?? objectives.count),
                  objectives.indices.allSatisfy({ !isQueued($0) || objectives[$0].progress == 0 }) else { return false }
        } else if activeLeg != nil || definition.goals.count > 2 { return false }

        let sweeps = objectives.compactMap { objective -> ([GridPos], Int)? in
            if case .sweep(let cells, _) = objective.goal { return (cells, objective.remaining) }
            return nil
        }
        guard let (cells, remaining) = sweeps.first else { return unclearedMarks == nil }
        guard sweeps.count == 1, let unclearedMarks, unclearedMarks.count == remaining,
              Set(cells).count == cells.count, Set(unclearedMarks).count == remaining else { return false }
        return cells.allSatisfy { (0..<BoardState.rows).contains($0.row) && (0..<BoardState.cols).contains($0.col) }
            && Set(unclearedMarks).isSubset(of: Set(cells))
    }

    public var progressFraction: Double {
        objectives.reduce(0.0) { $0 + Double($1.progress) / Double($1.goal.target) } / Double(objectives.count)
    }

    init(_ definition: CravingStage) {
        self.definition = definition
        movesRemaining = definition.moveLimit
        objectives = definition.goals.map { CravingObjective(goal: $0) }
        activeLeg = definition.isRelay ? 0 : nil
        unclearedMarks = definition.goals.compactMap { goal -> [GridPos]? in
            if case .sweep(let cells, _) = goal { return cells }
            return nil
        }.first
    }

    mutating func spendSwap() { movesRemaining -= 1 }

    mutating func collect(_ kind: StandardTileKind?, at cell: GridPos, via source: CravingClearSource) {
        for index in objectives.indices where isActive(index) && objectives[index].remaining > 0 {
            switch objectives[index].goal {
            case .sweep(_, let matchesOnly):
                if (!matchesOnly || source.isMatch), let mark = unclearedMarks?.firstIndex(of: cell) {
                    unclearedMarks?.remove(at: mark)
                    objectives[index].add(1)
                }
            default:
                if let kind {
                    objectives[index].add(objectives[index].goal.collectionCredit(kind, at: cell, via: source))
                }
            }
        }
    }

    var refillBias: (kind: StandardTileKind, extraWeight: Int)? {
        for (index, objective) in objectives.enumerated() where isActive(index) && objective.remaining > 0 {
            let kind: StandardTileKind
            switch objective.goal {
            case .snacks(let target, _), .order(let target, _, _): kind = target
            case .favorites: kind = .bigMac
            default: continue
            }
            let close = movesRemaining <= 3 && objective.remaining <= 6
            let weight = 16 + min(14, definition.difficultyTier)
            return (kind, close ? weight + 26 : weight)
        }
        return nil
    }

    mutating func finishSwap(_ steps: [BoardStep], blocked reason: GameOverReason?) {
        for index in objectives.indices where isActive(index) && objectives[index].remaining > 0 {
            let goal = objectives[index].goal
            switch goal {
            case .snacks, .favorites, .order, .sweep: break
            case .puppies:
                for case .puppyRescued in steps { objectives[index].add(1) }
            case .snores:
                for case .snorePopped in steps { objectives[index].add(1) }
            case .specials(let special, _):
                for case .specialTriggered(let kind, _, _, _) in steps where special.counts(kind) {
                    objectives[index].add(1)
                }
            case .make(let special, _):
                for case .specialCreated(_, let tile) in steps where special.matches(tile.special) {
                    objectives[index].add(1)
                }
            case .combine(let pair):
                for case .specialTriggered(let kind, _, _, _) in steps where kind == pair.activation {
                    objectives[index].add(1)
                }
            case .bigTurns:
                let tiles = steps.reduce(0) { total, step in
                    switch step {
                    case .matchCleared(let cells, _, _, _), .specialTriggered(_, _, let cells, _): total + cells.count
                    case .puppyRescued(_, let cells, _): total + max(0, cells.count - 1)
                    default: total
                    }
                }
                if tiles >= CravingGoal.bigTurnMinimum { objectives[index].add(1) }
            case .cascades(let depth, _):
                let reached = steps.contains { step in
                    if case .matchCleared(_, let wave, _, _) = step { return wave >= depth }
                    return false
                }
                if reached { objectives[index].add(1) }
            }
        }
        if let leg = activeLeg, objectives.indices.contains(leg), objectives[leg].remaining == 0 {
            activeLeg = leg + 1
        }
        if objectives.allSatisfy({ $0.remaining == 0 }) {
            let stars = movesRemaining >= 5 ? 3 : (movesRemaining >= 2 ? 2 : 1)
            result = .cleared(stars: stars, bonusMoves: movesRemaining)
        } else if let reason {
            result = .blocked(reason)
        } else if movesRemaining == 0 {
            result = .outOfSwaps
        }
    }

    mutating func block(_ reason: GameOverReason) { result = .blocked(reason) }

    /// Prefer visible progress toward an unfinished goal without predicting the refill.
    func rankedMoves(in board: BoardState) -> [ValidMove] {
        let moves = MoveValidator.findAllValidMoves(in: board)
        let remainingMarks = Set(markedCells)
        let puppies = board.grid.enumerated().flatMap { row, tiles in
            tiles.indices.compactMap { col in
                tiles[col]?.kind.isPuppy == true ? GridPos(row: row, col: col) : nil
            }
        }
        var ranked: [(offset: Int, move: ValidMove, value: Int)] = []
        for (offset, move) in moves.enumerated() {
            var swapped = board
            swapped.swapTiles(at: move.from, and: move.to)
            let groups = swapped.findMatches()
            let hits = Set(groups.flatMap(\.positions))
            let pair = [swapped[move.from], swapped[move.to]].compactMap { $0 }
            let combo = pair.filter { $0.special.isSpecial }.count == 2
            let swirl = pair.contains(where: { $0.special == .goldenSwirl })
            let swirlTarget = swirl && !combo ? pair.first(where: { $0.special != .goldenSwirl })?.kind.standardKind : nil
            let blast = combo || swirl
                || hits.contains(where: { swapped[$0]?.special.isSpecial == true })
            let padThai = pair.contains { $0.kind.isPadThai } || hits.contains { cell in
                cell.orthogonalNeighbors(rows: BoardState.rows, cols: BoardState.cols).contains { swapped[$0]?.kind.isPadThai == true }
            }
            let axis: SwipeAxis = move.from.row == move.to.row ? .horizontal : .vertical
            var value = hits.count + (combo ? 12 : 0)
            for (index, objective) in objectives.enumerated() where isActive(index) && objective.remaining > 0 {
                switch objective.goal {
                case .snacks, .favorites, .order:
                    for group in groups {
                        let source = CravingClearSource.match(.init(group: group, depth: 1))
                        for cell in group.positions {
                            value += objective.goal.collectionCredit(group.kind, at: cell, via: source) * 4
                        }
                    }
                    if case .order(let wanted, let rule, _) = objective.goal {
                        switch rule {
                        case .blasts:
                            if blast || padThai { value += 22 }
                            if swirlTarget == wanted { value += 34 }
                        case .cascades:
                            value += hits.map(\.row).max() ?? 0
                            if blast || padThai { value += 9 }
                        case .top, .bottom, .left, .right, .edges, .center:
                            // Clearing other snacks in the goal's area draws new tiles into play there.
                            value += hits.filter { rule.accepts(.blast, at: $0) }.count * 3
                        default: break
                        }
                    }
                case .sweep(_, let matchesOnly):
                    value += hits.intersection(remainingMarks).count * 25
                    value += hits.filter { hit in
                        remainingMarks.contains { ($0.col == hit.col && $0.row < hit.row) || $0.isAdjacent(to: hit) }
                    }.count * 2
                    if !matchesOnly {
                        if blast || padThai { value += 12 }
                        if let swirlTarget {
                            value += remainingMarks.filter { swapped[$0]?.kind.standardKind == swirlTarget }.count * 16
                        }
                    }
                case .snores:
                    let adjacent = Set(hits.flatMap { $0.orthogonalNeighbors(rows: BoardState.rows, cols: BoardState.cols) })
                    value += adjacent.filter { swapped[$0]?.isLockedBySnore == true }.count * 12
                case .puppies:
                    for puppy in puppies {
                        let after = puppy == move.from ? move.to : (puppy == move.to ? move.from : puppy)
                        value += hits.filter { $0.col == after.col && $0.row > after.row }.count * 12
                        value += hits.filter { abs($0.col - after.col) == 1 && $0.row > after.row }.count * 2
                        value += (after.row - puppy.row) * 12
                    }
                case .specials(let special, _):
                    if combo && special == .combinations { value += 28 }
                    if special == .padThai && padThai { value += 30 }
                    if special == .swirls && pair.contains(where: { $0.special == .goldenSwirl }) { value += 26 }
                    for tile in pair where combo && special.matches(tile.special) { value += 18 }
                    for cell in hits where swapped[cell].map({ special.matches($0.special) }) == true { value += 18 }
                    for group in groups where special.matches(group.earnedSpecial(swipeDirection: axis)) { value += 10 }
                case .make(let special, _):
                    value += groups.filter { special.matches($0.earnedSpecial(swipeDirection: axis)) }.count * 24
                case .combine(let wanted):
                    if wanted.matches(swapped[move.from]?.special, swapped[move.to]?.special) { value += 48 }
                case .bigTurns:
                    value += hits.count * 2
                    if blast || padThai { value += 24 }
                case .cascades:
                    if let lowest = hits.map(\.row).max() { value += lowest / 2 }
                    if padThai { value += 6 }
                }
            }
            ranked.append((offset, move, value))
        }
        return ranked.sorted { a, b in a.value == b.value ? a.offset < b.offset : a.value > b.value }.map(\.move)
    }
}

private extension CravingSpecial {
    func matches(_ modifier: SpecialModifier) -> Bool {
        switch (self, modifier) {
        case (.rockets, .korvRocket), (.bombs, .fiestaBomb), (.swirls, .goldenSwirl): true
        default: false
        }
    }
}
