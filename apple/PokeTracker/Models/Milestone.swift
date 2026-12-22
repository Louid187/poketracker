import Foundation

/// A point in a hunt worth a notice: 50 % / 90 % chance, or 1×, 2×, 3× the odds (0.6.1).
enum HuntMilestone: Hashable {
    case chance(Int)
    case odds(Int)

    static let enabledKey = "huntMilestones"
    static let all: [HuntMilestone] = [.chance(50), .odds(1), .odds(2), .chance(90), .odds(3)]

    var title: String {
        switch self {
        case .chance(let p): "\(p) % Chance"
        case .odds(let n): "\(n)× Odds"
        }
    }

    var symbol: String {
        switch self {
        case .chance: "percent"
        case .odds: "flag.checkered"
        }
    }

    func isReached(encounters: Int, odds: Odds) -> Bool {
        guard encounters > 0, odds.probability > 0, odds.probability < 1 else { return false }
        switch self {
        case .chance(let p): return odds.chance(after: encounters) >= Double(p) / 100
        case .odds(let n): return encounters >= Int((Double(n) / odds.probability).rounded())
        }
    }

    static func reached(encounters: Int, odds: Odds) -> Set<HuntMilestone> {
        Set(all.filter { $0.isReached(encounters: encounters, odds: odds) })
    }
}

extension Hunt {
    /// Milestones passed in this phase: towards the open targets where an Area Hunt has them.
    var milestones: Set<HuntMilestone> {
        HuntMilestone.reached(encounters: (targetHistory ?? history).equivalent, odds: targetOdds ?? odds)
    }
}
