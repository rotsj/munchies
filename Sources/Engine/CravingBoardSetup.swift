/// Prepares objectives using the normal generator, then keeps the first swap readable.
enum CravingBoardSetup {
    static func makeBoard(stage: CravingStage, seed: UInt64) -> BoardState {
        var seeds = SeededRNG(seed: seed)
        var board = BoardState(seed: seed)
        while true {
            TileSpawner.populateInitialBoard(board: &board, tier: stage.difficultyTier)
            if MoveValidator.findAllValidMoves(in: board).count >= 3 && prepare(stage, on: &board) {
                return board
            }
            board = BoardState(seed: seeds.next())
        }
    }

    private static func prepare(_ stage: CravingStage, on board: inout BoardState) -> Bool {
        for goal in stage.goals {
            switch goal {
            case .snores(let count):
                for index in 0..<count {
                    let hits = stage.difficultyTier >= 8 && index.isMultiple(of: 2) ? 2 : 1
                    guard placeSnore(hits: hits, on: &board) else { return false }
                }
            case .specials(let special, let target):
                let starters = special == .rockets ? min(2, max(1, target - 1)) : (special == .padThai ? min(2, target) : 1)
                for _ in 0..<starters {
                    guard placeSpecial(special, on: &board) else { return false }
                }
            case .combine(let pair):
                guard placePair(pair, on: &board) else { return false }
            case .snacks, .favorites, .puppies, .make, .cascades, .order, .sweep, .bigTurns:
                break
            }
        }
        if stage.goals.contains(where: { if case .order(_, .blasts, _) = $0 { true } else { false } }),
           !board.grid.joined().contains(where: { $0?.special == .goldenSwirl }) {
            guard placeSpecial(.swirls, on: &board) else { return false }
        }
        if stage.spotlight == .teido && !board.grid.joined().contains(where: { $0?.kind.isPadThai == true }) {
            guard placeSpecial(.padThai, on: &board) else { return false }
        }
        for case .puppies(let count) in stage.goals {
            for _ in 0..<count {
                guard placePuppy(row: stage.puppyStartRow, on: &board) else { return false }
            }
        }
        return MoveValidator.findAllValidMoves(in: board).count >= 3
    }

    private static func placePuppy(row: Int, on board: inout BoardState) -> Bool {
        // Offer two opening moves that make progress down its lane, even when
        // a later rescue takes several clears to finish.
        let moves = MoveValidator.findAllValidMoves(in: board)
        let start = board.rng.nextInt(upperBound: BoardState.cols)
        for offset in 0..<BoardState.cols {
            let col = (start + offset) % BoardState.cols
            let position = GridPos(row: row, col: col)
            guard isPlainSnack(board[position]) else { continue }
            var candidate = board
            candidate[position]?.kind = .puppy
            var exits = 0
            for move in moves where move.from != position && move.to != position {
                if matched(after: move, in: candidate).contains(where: { $0.col == col && $0.row > row }) { exits += 1 }
                if exits == 2 { break }
            }
            if exits == 2 && MoveValidator.findAllValidMoves(in: candidate).count >= 3 {
                board = candidate
                return true
            }
        }
        return false
    }

    private static func placeSnore(hits: Int, on board: inout BoardState) -> Bool {
        var open: Set<GridPos> = []
        for move in MoveValidator.findAllValidMoves(in: board) {
            let positions = matched(after: move, in: board)
            let match = Set(positions)
            let neighbors = Set(positions.flatMap { $0.orthogonalNeighbors(rows: BoardState.rows, cols: BoardState.cols) })
            for position in neighbors where !match.contains(position) && position != move.from && position != move.to {
                if isPlainSnack(board[position]) { open.insert(position) }
            }
        }
        let placed = board.snorePositionsOldestFirst
        func distance(_ position: GridPos) -> Int {
            placed.map { abs($0.row - position.row) + abs($0.col - position.col) }.min() ?? 0
        }
        let spread = open.sorted { lhs, rhs in
            let left = distance(lhs), right = distance(rhs)
            return left == right ? lhs < rhs : left > right
        }
        for position in spread {
            var candidate = board
            let bubble = candidate.makeSnoreBubble(hits: hits, isDrifting: false)
            candidate[position]?.snore = bubble
            if MoveValidator.findAllValidMoves(in: candidate).count >= 3 {
                board = candidate
                return true
            }
        }
        return false
    }

    private static func placeSpecial(_ special: CravingSpecial, on board: inout BoardState) -> Bool {
        guard let position = matchingPosition(in: board, needsNeighbor: special == .combinations) else { return false }
        switch special {
        case .rockets:
            board[position]?.special = .korvRocket(.horizontal)
        case .bombs:
            board[position]?.special = .fiestaBomb
        case .swirls:
            board[position]?.special = .goldenSwirl
        case .padThai:
            board[position]?.kind = .padThai
        case .combinations:
            guard let neighbor = position.orthogonalNeighbors(rows: BoardState.rows, cols: BoardState.cols)
                .first(where: { isPlainSnack(board[$0]) }) else { return false }
            board[position]?.special = .korvRocket(.horizontal)
            board[neighbor]?.special = .fiestaBomb
        }
        return true
    }

    private static func placePair(_ pair: CravingPair, on board: inout BoardState) -> Bool {
        var candidates: [(GridPos, GridPos)] = []
        for row in 0..<BoardState.rows {
            for col in 0..<BoardState.cols {
                let origin = GridPos(row: row, col: col)
                guard isPlainSnack(board[origin]) else { continue }
                for neighbor in origin.orthogonalNeighbors(rows: BoardState.rows, cols: BoardState.cols)
                where origin < neighbor && isPlainSnack(board[neighbor]) {
                    candidates.append((origin, neighbor))
                }
            }
        }
        guard !candidates.isEmpty else { return false }
        let (first, second) = candidates[board.rng.nextInt(upperBound: candidates.count)]
        let (a, b) = pair.starters
        board[first]?.special = a
        board[second]?.special = b
        return true
    }

    private static func matchingPosition(in board: BoardState, needsNeighbor: Bool) -> GridPos? {
        for move in MoveValidator.findAllValidMoves(in: board) {
            for cell in matched(after: move, in: board) {
                let position = cell == move.from ? move.to : (cell == move.to ? move.from : cell)
                guard isPlainSnack(board[position]) else { continue }
                if !needsNeighbor || position.orthogonalNeighbors(rows: BoardState.rows, cols: BoardState.cols)
                    .contains(where: { isPlainSnack(board[$0]) }) { return position }
            }
        }
        return nil
    }

    private static func isPlainSnack(_ tile: Tile?) -> Bool {
        guard let tile else { return false }
        return tile.kind.standardKind != nil && !tile.isLockedBySnore && tile.special == .none
    }

    private static func matched(after move: ValidMove, in board: BoardState) -> [GridPos] {
        var after = board
        after.swapTiles(at: move.from, and: move.to)
        return after.findMatches().flatMap { $0.positions.sorted() }
    }
}
