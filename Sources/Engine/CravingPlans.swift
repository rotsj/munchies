/// Indexed books of compatible assignments. Board seeds never affect what gets dealt.
enum CravingPlans {
    struct Plan {
        let moves: Int
        let goals: [CravingGoal]
        let spotlight: CravingSurge
        let relay: Bool

        init(_ moves: Int, _ goals: [CravingGoal], _ spotlight: CravingSurge = .none, relay: Bool = false) {
            self.moves = moves
            self.goals = goals
            self.spotlight = spotlight
            self.relay = relay
        }
    }

    private enum Slot: Int, CaseIterable {
        case firstPair, secondPair, counter, visit
    }

    static func plan(index: Int, chapter: Int, slot: Int, seed: UInt64) -> Plan {
        switch index {
        case 0: return Plan(13, [.snacks(.biltemaCombo, 12)])
        case 1: return Plan(12, [.snores(4)])
        case 2: return Plan(12, [.puppies(1)])
        case 3: return Plan(12, [.favorites(28)], .cupcake)
        case 4: return Plan(15, [.snacks(.biltemaCombo, 16), .snores(3)])
        case 8: return Plan(13, [.specials(.rockets, 2)], .teido)
        default: break
        }

        let chapterIndex = chapter - 1
        let goals: [CravingGoal]
        let isFinale = slot == CravingStage.stagesPerChapter
        if isFinale {
            if (UInt64(chapterIndex) ^ seed) & 1 == 0 {
                let rank = draw(chapterIndex / 2, from: relays.count, seed: seed ^ 0x1CF5)
                goals = relays[rank]
            } else {
                // A marked counter can go first or second. Marks for leg two
                // appear only when leg one has cleared.
                let size = marks.count * relayGoals.count
                let rank = draw(chapterIndex / 2, from: size * 2, seed: seed ^ 0xD317)
                let pair = [marks[(rank % size) / relayGoals.count], relayGoals[rank % relayGoals.count]]
                goals = rank < size ? pair : Array(pair.reversed())
            }
        } else {
            var slots = Slot.allCases
            var rng = SeededRNG(seed: seed ^ (UInt64(chapter) &* 0x9E37_79B9))
            for index in stride(from: slots.count - 1, through: 1, by: -1) {
                slots.swapAt(index, rng.nextInt(upperBound: index + 1))
            }
            let role = slots[slot - 1]
            switch role {
            case .firstPair, .secondPair:
                if role == .secondPair && chapter >= 2 && (chapterIndex % 3 + Int(seed % 3)) % 3 != 0 {
                    return shortRelay(chapterIndex, seed: seed)
                }
                let position = chapterIndex * 2 + role.rawValue
                goals = pairs[draw(position, from: pairs.count, seed: seed ^ 0x3C89)]
            case .counter:
                let size = marks.count * counterPartners.count
                let rank = draw(chapterIndex, from: size, seed: seed ^ 0xCAFE)
                goals = [marks[rank / counterPartners.count], counterPartners[rank % counterPartners.count]]
            case .visit:
                let rescue = (UInt64(chapterIndex) ^ seed) & 1 == 0
                let rank = draw(chapterIndex / 2, from: marks.count, seed: seed ^ (rescue ? 0xB04E : 0x5A0E))
                let task: CravingGoal = rescue ? .puppies(index >= 20 && rank.isMultiple(of: 3) ? 2 : 1) : .snores(4)
                goals = [task, marks[rank]]
            }
        }

        let spotlight: CravingSurge = goals.contains(.favorites(30)) ? .cupcake
            : (goals.contains(.specials(.padThai, 3)) ? .teido : .none)
        let moves = 13 + goals.reduce(0) { $0 + effort($1) } + (isFinale ? 3 : 0)
        return Plan(moves, goals, spotlight, relay: isFinale)
    }

    private static func shortRelay(_ ordinal: Int, seed: UInt64) -> Plan {
        let pairCount = quickOrders.count * quickZones.count
        let size = pairCount * closers.count
        let rank = draw(ordinal, from: size * 2, seed: seed ^ 0x2A86)
        let pair = (rank % size) / closers.count
        let order = quickOrders[pair / quickZones.count]
        let zone = quickZones[pair % quickZones.count]
        let finish = closers[rank % closers.count]
        let goals = rank < size ? [order, zone, finish] : [zone, order, finish]
        return Plan(24, goals, relay: true)
    }

    private static func effort(_ goal: CravingGoal) -> Int {
        switch goal {
        case .sweep(_, true): 5
        case .order(_, .cascades, _), .order(_, .blasts, _), .puppies(2), .specials(.rockets, _): 4
        case .combine: 2
        default: 3
        }
    }

    private static let orders: [CravingGoal] = StandardTileKind.allCases.flatMap { snack in
        [.snacks(snack, 17)] + CravingOrderRule.allCases.map { rule in
            switch rule {
            case .matches: .order(snack, rule, 13)
            case .blasts: .order(snack, rule, 7)
            case .cascades, .center: .order(snack, rule, 6)
            case .large: .order(snack, rule, 4)
            case .bottom: .order(snack, rule, 7)
            case .edges: .order(snack, rule, 8)
            case .horizontal, .vertical: .order(snack, rule, 9)
            case .top, .left, .right, .opening: .order(snack, rule, 10)
            }
        }
    } + [.favorites(30)]

    private static let techniques: [CravingGoal] = [
        .make(.rockets, 2), .make(.bombs, 1), .specials(.rockets, 3), .specials(.bombs, 2),
        .specials(.swirls, 1), .specials(.padThai, 3), .cascades(depth: 2, count: 4),
        .cascades(depth: 3, count: 2), .bigTurns(3)
    ] + CravingPair.allCases.map(CravingGoal.combine)

    private static let counterPartners = orders + techniques.filter { $0 != .combine(.twoSwirls) }
    private static let quickOrders: [CravingGoal] = StandardTileKind.allCases.flatMap { kind in
        [.snacks(kind, 8), .order(kind, .opening, 6), .order(kind, .horizontal, 6), .order(kind, .vertical, 6)]
    }
    private static let quickZones: [CravingGoal] = StandardTileKind.allCases.flatMap { kind in
        [.order(kind, .top, 6), .order(kind, .bottom, 5), .order(kind, .left, 6), .order(kind, .right, 6),
         .order(kind, .edges, 5), .order(kind, .center, 4)]
    }
    private static let closers: [CravingGoal] = [.make(.rockets, 1), .bigTurns(1), .cascades(depth: 2, count: 1), .cascades(depth: 3, count: 1)]
    private static let relayGoals = orders.filter {
        switch $0 {
        case .order(_, .blasts, _), .order(_, .large, _): false
        default: true
        }
    } + [.make(.rockets, 2), .cascades(depth: 2, count: 3), .bigTurns(2)]

    private static let pairs = {
        let goals = orders + techniques + [.puppies(1), .snores(4)]
        return goals.enumerated().flatMap { index, first in
            goals.dropFirst(index + 1).compactMap { second in
                compatible(first, second) ? [first, second] : nil
            }
        }
    }()

    private static let relays = relayGoals.flatMap { first in
        relayGoals.compactMap { second in
            compatible(first, second) ? [first, second] : nil
        }
    }

    private static func compatible(_ a: CravingGoal, _ b: CravingGoal) -> Bool {
        guard a != b else { return false }

        func snack(_ goal: CravingGoal) -> StandardTileKind? {
            switch goal {
            case .snacks(let kind, _), .order(let kind, _, _): kind
            default: nil
            }
        }
        if let kind = snack(a), kind == snack(b) {
            switch (a, b) {
            case (.order(_, .top, _), .order(_, .bottom, _)), (.order(_, .bottom, _), .order(_, .top, _)),
                 (.order(_, .left, _), .order(_, .right, _)), (.order(_, .right, _), .order(_, .left, _)),
                 (.order(_, .opening, _), .order(_, .cascades, _)), (.order(_, .cascades, _), .order(_, .opening, _)),
                 (.order(_, .edges, _), .order(_, .center, _)), (.order(_, .center, _), .order(_, .edges, _)):
                break
            default:
                return false
            }
        }
        if (a == .favorites(30) && b == .specials(.padThai, 3)) || (b == .favorites(30) && a == .specials(.padThai, 3)) {
            return false
        }
        switch (a, b) {
        case (.cascades, .cascades), (.specials, .specials), (.combine, .combine),
             (.combine, .specials), (.specials, .combine),
             (.combine(.twoSwirls), .order(_, .blasts, _)), (.order(_, .blasts, _), .combine(.twoSwirls)):
            return false
        default:
            return true
        }
    }

    private static let marks: [CravingGoal] = {
        typealias Offset = (row: Int, col: Int)
        let pockets: [[Offset]] = [
            [(0, 0), (0, 1), (0, 2)], [(0, 0), (1, 0), (2, 0)],
            [(0, 0), (0, 1), (1, 1)], [(0, 0), (1, 1), (2, 2)],
            [(0, 2), (1, 1), (2, 0)], [(0, 0), (1, 0), (1, 1)]
        ]
        let wide: [[Offset]] = [
            [(0, 0), (1, 1), (2, 2), (3, 3), (4, 4), (5, 5)],
            [(0, 0), (0, 2), (0, 4), (1, 1), (1, 3), (1, 5)],
            [(0, 0), (0, 1), (0, 2), (0, 5), (0, 6), (0, 7)],
            [(0, 0), (0, 3), (0, 6), (4, 0), (4, 3), (4, 6)],
            [(0, 0), (0, 4), (2, 0), (2, 4), (4, 0), (4, 4)],
            [(0, 0), (0, 6), (2, 3), (4, 0), (4, 6), (6, 3)],
            [(0, 0), (1, 0), (2, 0), (5, 0), (6, 0), (7, 0)],
            [(0, 0), (1, 2), (2, 0), (4, 4), (5, 6), (6, 4)]
        ]
        var seen: Set<[GridPos]> = []
        var layouts: [[GridPos]] = []

        func place(_ shape: [Offset], at anchor: GridPos) -> [GridPos] {
            shape.map { GridPos(row: anchor.row + $0.row, col: anchor.col + $0.col) }
        }

        func add(_ cells: [GridPos]) {
            let sorted = cells.sorted()
            if Set(sorted).count == 6 && seen.insert(sorted).inserted { layouts.append(sorted) }
        }

        let anchors = [0, 3, 6].flatMap { row in [0, 3, 5].map { GridPos(row: row, col: $0) } }
        for (index, first) in anchors.enumerated() {
            for second in anchors.dropFirst(index + 1) {
                for (shape, pocket) in pockets.enumerated() {
                    let partner = pockets[(shape + index + 1) % pockets.count]
                    add(place(pocket, at: first) + place(partner, at: second))
                }
            }
        }
        for shape in wide {
            let lastRow = shape.map(\.row).max() ?? 0
            let lastCol = shape.map(\.col).max() ?? 0
            for row in 0..<(BoardState.rows - lastRow) {
                for col in 0..<(BoardState.cols - lastCol) {
                    let anchor = GridPos(row: row, col: col)
                    add(place(shape, at: anchor))
                    add(place(shape.map { ($0.row, lastCol - $0.col) }, at: anchor))
                }
            }
        }
        return layouts.flatMap { layout in
            var goals: [CravingGoal] = [.sweep(layout, matchesOnly: false)]
            if layout.filter({ $0.row == BoardState.rows - 1 }).count <= 2 {
                goals.append(.sweep(layout, matchesOnly: true))
            }
            return goals
        }
    }()

    private static func draw(_ ordinal: Int, from size: Int, seed: UInt64) -> Int {
        let cycle = UInt64(ordinal / size)
        let position = ordinal % size
        let key = seed &+ cycle &* 0x9E37_79B9_7F4A_7C15
        if cycle > 0 && position <= 1 {
            let lastKey = key &- 0x9E37_79B9_7F4A_7C15
            if permute(0, size: size, key: key) == permute(size - 1, size: size, key: lastKey) {
                return permute(1 - position, size: size, key: key)
            }
        }
        return permute(position, size: size, key: key)
    }

    /// A keyed Feistel permutation deals without replacement. Cycle walking
    /// restricts the permutation to the requested book size.
    private static func permute(_ position: Int, size: Int, key: UInt64) -> Int {
        let bits = Int.bitWidth - (size - 1).leadingZeroBitCount
        let half = (bits + 1) / 2
        let mask = UInt64((1 << half) - 1)
        var index = position
        repeat {
            var left = UInt64(index >> half)
            var right = UInt64(index) & mask
            var rounds = SeededRNG(seed: key)
            for _ in 0..<4 {
                var mix = SeededRNG(seed: right ^ rounds.next())
                (left, right) = (right, left ^ (mix.next() & mask))
            }
            index = Int((left << half) | right)
        } while index >= size
        return index
    }
}
