import Engine

struct GoalGuide {
    let title: String
    let icon: String?
    let symbol: String
    let instructions: String
    let diagram: String?

    init(_ title: String, icon: String? = nil, symbol: String = "", instructions: String, diagram: String? = nil) {
        self.title = title
        self.icon = icon
        self.symbol = symbol
        self.instructions = instructions
        self.diagram = diagram
    }

    init(_ goal: CravingGoal) {
        switch goal {
        case .snacks(let kind, _):
            self.init(Self.snackName(kind), icon: "tile-\(kind.rawValue)", instructions: "Clear the pictured snack. Matches, power-up blasts, and puppy rescue blasts all count.")
        case .order(let kind, let rule, _):
            let (label, how) = Self.orderRule(rule)
            self.init("\(Self.snackName(kind)) · \(label)", icon: "tile-\(kind.rawValue)", instructions: how)
        case .sweep(_, let matchesOnly):
            if matchesOnly {
                self.init("Match marked cells", symbol: "◆", instructions: "Make a match on every diamond. A diamond stays on its square when tiles move. Only matches on that square remove it.")
            } else {
                self.init("Clear marked cells", symbol: "◆", instructions: "Clear the tile on every diamond with a match or a blast. Diamonds stay on their squares when tiles move.")
            }
        case .combine(let pair):
            let (title, recipe) = Self.comboRecipe(pair)
            self.init(title, symbol: "↔✦", instructions: "Swap these two power-ups together when they touch. \(recipe)")
        case .bigTurns:
            let size = CravingGoal.bigTurnMinimum
            self.init("\(size)+ tiles in a swap", symbol: "✧", instructions: "Clear at least \(size) tiles in one swap for one credit. All matches, cascades, and blasts from that swap count. Try combining power-ups.")
        case .favorites:
            self.init("Cupcakes + Big Macs", icon: "tile-bigMac", instructions: "Clear Cupcakes or Big Macs in a match or blast. Each one gives two credits toward this goal.")
        case .puppies:
            self.init("Puppies home", icon: "tile-puppy", instructions: "Guide each puppy to the bottom row. Clear snacks below its column so it drops. Vertical matches and rocket blasts can drop it several rows at once.")
        case .snores:
            self.init("Snores popped", symbol: "Zzz", instructions: "Match beside a Zzz bubble or hit it with a power-up. A double bubble needs two hits. Each bubble counts when it pops.")
        case .cascades(let depth, _):
            self.init("\(depth)× cascades", symbol: "×\(depth)", instructions: "A cascade happens when falling snacks form another match. Reach \(depth)× or higher in a single swap for one credit. Try matches lower on the board so more snacks can fall.")
        case .specials(.combinations, _):
            self.init("Specials combined", symbol: "↔✦", instructions: "Swap two adjacent power-ups with each other. Rockets come from four in a line, bombs from five in an L or T, and swirls from five in a line. Each direct combination counts once.")
        case .specials(.padThai, _):
            self.init("Pad Thai blasts", icon: "tile-padThai", instructions: "Swap a Pad Thai bowl with a nearby snack or make a match next to it. Its cross-shaped blast counts once.")
        case .specials(let special, _):
            let recipe = Self.powerUp(special)
            self.init(recipe.fireTitle, icon: recipe.icon, symbol: recipe.symbol,
                      instructions: "\(recipe.make) \(recipe.fire)", diagram: recipe.pattern)
        case .make(let special, _):
            let recipe = Self.powerUp(special)
            self.init(recipe.makeTitle, icon: recipe.icon, symbol: recipe.symbol,
                      instructions: "\(recipe.make) The goal advances when the power-up appears from your match.", diagram: recipe.pattern)
        }
    }

    private static func snackName(_ kind: StandardTileKind) -> String {
        switch kind {
        case .cupcake: "Cupcakes"
        case .teido: "Teido tiles"
        case .hermanosTaco: "Hermanos Tacos"
        case .partillePoke: "Poke Bowls"
        case .biltemaCombo: "Biltema Combos"
        case .bigMac: "Big Macs"
        }
    }

    private static func orderRule(_ rule: CravingOrderRule) -> (String, String) {
        switch rule {
        case .matches: ("Matches", "Clear the pictured snack by matching three or more of its kind. Matches during a cascade count too.")
        case .blasts: ("Blasts", "Clear the pictured snack with power-up or puppy rescue blasts. Swap a Soft-Ice Swirl with that snack to clear its kind across the board.")
        case .cascades: ("Cascades", "Clear the pictured snack in a match at 2× or higher during a cascade. A lower match leaves more room for tiles to fall and match again.")
        case .opening: ("First match", "Clear the pictured snack in the match made directly by your swap, before tiles fall.")
        case .horizontal: ("Row matches", "Clear the pictured snack in horizontal lines. Only the horizontal part of an L or T match counts.")
        case .vertical: ("Column matches", "Clear the pictured snack in vertical lines. Only the vertical part of an L or T match counts.")
        case .large: ("4+ matches", "Clear the pictured snack in a match of four or more. A straight line of four, a five-tile line, or an L or T all count.")
        case .top: ("Top", "Clear the pictured snack in the top four rows. Matches and blasts count where the tile is cleared.")
        case .bottom: ("Bottom", "Clear the pictured snack in the bottom four rows. Matches and blasts count where the tile is cleared.")
        case .left: ("Left", "Clear the pictured snack in the left four columns. Matches and blasts count where the tile is cleared.")
        case .right: ("Right", "Clear the pictured snack in the right four columns. Matches and blasts count where the tile is cleared.")
        case .edges: ("Outer edge", "Clear the pictured snack on any outside edge of the board. Matches and blasts count where the tile is cleared.")
        case .center: ("Center", "Clear the pictured snack inside the middle three rows and middle four columns. Matches and blasts both count.")
        }
    }

    private static func comboRecipe(_ pair: CravingPair) -> (String, String) {
        let rocket = "Make a rocket with four in a line."
        let bomb = "Make a Fiesta Bomb with five in an L or T."
        let swirl = "Make a Soft-Ice Swirl with five in a line."
        return switch pair {
        case .twoRockets: ("Rocket + Rocket", rocket)
        case .rocketBomb: ("Rocket + Bomb", "\(rocket) \(bomb)")
        case .twoBombs: ("Bomb + Bomb", bomb)
        case .swirlRocket: ("Swirl + Rocket", "\(swirl) \(rocket)")
        case .swirlBomb: ("Swirl + Bomb", "\(swirl) \(bomb)")
        case .twoSwirls: ("Swirl + Swirl", swirl)
        }
    }

    private struct PowerUp {
        let makeTitle: String
        let fireTitle: String
        let icon: String?
        let symbol: String
        let make: String
        let fire: String
        let pattern: String?
    }

    private static func powerUp(_ kind: CravingSpecial) -> PowerUp {
        switch kind {
        case .rockets:
            PowerUp(makeTitle: "Rockets made", fireTitle: "Rockets fired", icon: "event-rocket", symbol: "",
                    make: "Match four of the same snack in a line to make a Korv Rocket.",
                    fire: "Match the rocket tile with its own snack type or swap it with another power-up. The arrow shows which line it clears.",
                    pattern: "● ● ● ●")
        case .bombs:
            PowerUp(makeTitle: "Fiesta Bombs made", fireTitle: "Fiesta Bombs fired", icon: nil, symbol: "✦",
                    make: "Match five of the same snack in an L or T to make a Fiesta Bomb.",
                    fire: "Match the marked tile with its own snack type or swap it with another power-up to set it off.",
                    pattern: "●\n●\n● ● ●")
        case .swirls:
            PowerUp(makeTitle: "Swirls made", fireTitle: "Soft-Ice Swirls fired", icon: "tile-biltemaCombo", symbol: "",
                    make: "Match five of the same snack in a line to make a Golden Soft-Ice Swirl.",
                    fire: "Swap the swirl with a nearby snack to clear that snack type, or combine it with another power-up.",
                    pattern: "● ● ● ● ●")
        case .combinations, .padThai:
            PowerUp(makeTitle: "Power-ups made", fireTitle: "Power-ups fired", icon: nil, symbol: "✦",
                    make: "Match four or five of the same snack to make a power-up.",
                    fire: "Combine adjacent power-ups to clear more of the board.", pattern: nil)
        }
    }
}
