/// How a snack order must be served. The board zones are fixed cell positions.
public enum CravingOrderRule: String, CaseIterable, Codable, Hashable, Sendable {
    case matches, blasts, cascades, opening, horizontal, vertical, large
    case top, bottom, left, right, edges, center

    func accepts(_ source: CravingClearSource, at cell: GridPos) -> Bool {
        switch self {
        case .matches: source.isMatch
        case .blasts: !source.isMatch
        case .cascades:
            if case .match(let match) = source { match.depth >= 2 } else { false }
        case .opening:
            if case .match(let match) = source { match.depth == 1 } else { false }
        case .horizontal:
            if case .match(let match) = source { match.group.horizontal.contains(cell) } else { false }
        case .vertical:
            if case .match(let match) = source { match.group.vertical.contains(cell) } else { false }
        case .large:
            if case .match(let match) = source { match.group.positions.count >= 4 } else { false }
        case .top: cell.row < 4
        case .bottom: cell.row >= BoardState.rows - 4
        case .left: cell.col < BoardState.cols / 2
        case .right: cell.col >= BoardState.cols / 2
        case .edges: cell.row == 0 || cell.row == BoardState.rows - 1 || cell.col == 0 || cell.col == BoardState.cols - 1
        case .center: (3...5).contains(cell.row) && (2...5).contains(cell.col)
        }
    }
}

enum CravingClearSource {
    case match(Match)
    case blast

    struct Match {
        let group: MatchGroup
        let depth: Int
    }

    var isMatch: Bool {
        if case .match = self { true } else { false }
    }
}

public enum CravingPair: String, CaseIterable, Codable, Hashable, Sendable {
    case twoRockets, rocketBomb, twoBombs, swirlRocket, swirlBomb, twoSwirls

    var activation: SpecialActivationKind {
        switch self {
        case .twoRockets: .rocketPlusRocket
        case .rocketBomb: .rocketPlusBomb
        case .twoBombs: .bombPlusBomb
        case .swirlRocket: .swirlPlusRocket
        case .swirlBomb: .swirlPlusBomb
        case .twoSwirls: .swirlPlusSwirl
        }
    }

    var starters: (SpecialModifier, SpecialModifier) {
        let rocket = SpecialModifier.korvRocket(.horizontal)
        return switch self {
        case .twoRockets: (rocket, .korvRocket(.vertical))
        case .rocketBomb: (rocket, .fiestaBomb)
        case .twoBombs: (.fiestaBomb, .fiestaBomb)
        case .swirlRocket: (.goldenSwirl, rocket)
        case .swirlBomb: (.goldenSwirl, .fiestaBomb)
        case .twoSwirls: (.goldenSwirl, .goldenSwirl)
        }
    }

    func matches(_ a: SpecialModifier?, _ b: SpecialModifier?) -> Bool {
        func normalize(_ modifier: SpecialModifier?) -> SpecialModifier? {
            if case .korvRocket = modifier { return .korvRocket(.horizontal) }
            return modifier
        }
        let (first, second) = starters
        let left = normalize(first), right = normalize(second)
        return (normalize(a) == left && normalize(b) == right) || (normalize(a) == right && normalize(b) == left)
    }
}
