import Foundation

public struct SeededRandomNumberGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) {
        state = seed == 0 ? 0x9E3779B97F4A7C15 : seed
    }

    public mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
}

public struct BehaviorContext: Sendable {
    public var intensity: BehaviorIntensity
    public var isDoNotDisturb: Bool
    public var hour: Int
    public var secondsSinceInteraction: TimeInterval

    public init(
        intensity: BehaviorIntensity,
        isDoNotDisturb: Bool,
        hour: Int,
        secondsSinceInteraction: TimeInterval
    ) {
        self.intensity = intensity
        self.isDoNotDisturb = isDoNotDisturb
        self.hour = hour
        self.secondsSinceInteraction = secondsSinceInteraction
    }
}

public struct BehaviorEngine: Sendable {
    public init() {}

    public func nextBehavior<R: RandomNumberGenerator>(context: BehaviorContext, using random: inout R) -> PetBehavior {
        if context.isDoNotDisturb {
            return context.secondsSinceInteraction > 120 ? .sleep : .idle
        }

        var weighted: [(PetBehavior, Int)] = [
            (.idle, 24), (.look, 15), (.groom, 12), (.stand, 8),
            (.wave, 7), (.walkLeft, 12), (.walkRight, 12), (.pounce, 5), (.sleep, 5)
        ]

        if context.hour >= 23 || context.hour < 7 || context.secondsSinceInteraction > 600 {
            weighted = weighted.map { behavior, weight in
                (behavior, behavior == .sleep ? weight + 30 : weight)
            }
        }

        switch context.intensity {
        case .quiet:
            weighted = weighted.map { behavior, weight in
                let active = [PetBehavior.walkLeft, .walkRight, .pounce, .wave].contains(behavior)
                return (behavior, active ? max(1, weight / 3) : weight)
            }
            weighted.append((.idle, 20))
        case .balanced:
            break
        case .lively:
            weighted.append(contentsOf: [(.walkLeft, 8), (.walkRight, 8), (.pounce, 6), (.wave, 5)])
        }

        let total = weighted.reduce(0) { $0 + $1.1 }
        var roll = Int.random(in: 0..<max(1, total), using: &random)
        for (behavior, weight) in weighted {
            if roll < weight { return behavior }
            roll -= weight
        }
        return .idle
    }

    public func nextDecisionDelay<R: RandomNumberGenerator>(
        intensity: BehaviorIntensity,
        using random: inout R
    ) -> TimeInterval {
        let range: ClosedRange<Double>
        switch intensity {
        case .quiet: range = 16...30
        case .balanced: range = 8...20
        case .lively: range = 5...14
        }
        return Double.random(in: range, using: &random)
    }
}
