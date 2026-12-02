import Foundation

struct TimerPreset: Identifiable, Codable {
    var id: String
    var name: String
    var detail: String
    var work: Int
    var rest: Int
    var rounds: Int
    var symbol: String
    var preparationSeconds: Int = 0
    var cooldownSeconds: Int = 0

    init(
        id: String,
        name: String,
        detail: String,
        work: Int,
        rest: Int,
        rounds: Int,
        symbol: String,
        preparationSeconds: Int = 0,
        cooldownSeconds: Int = 0
    ) {
        self.id = id
        self.name = name
        self.detail = detail
        self.work = work
        self.rest = rest
        self.rounds = rounds
        self.symbol = symbol
        self.preparationSeconds = max(0, preparationSeconds)
        self.cooldownSeconds = max(0, cooldownSeconds)
    }

    private enum CodingKeys: String, CodingKey {
        case id, name, detail, work, rest, rounds, symbol
        case preparationSeconds, cooldownSeconds
        case preparationEnabled, cooldownEnabled
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(String.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        detail = try values.decodeIfPresent(String.self, forKey: .detail) ?? "Custom"
        work = try values.decode(Int.self, forKey: .work)
        rest = try values.decode(Int.self, forKey: .rest)
        rounds = try values.decode(Int.self, forKey: .rounds)
        symbol = try values.decodeIfPresent(String.self, forKey: .symbol) ?? "timer"
        let decodedPrep = max(0, try values.decodeIfPresent(Int.self, forKey: .preparationSeconds) ?? 0)
        if let legacyPrepEnabled = try values.decodeIfPresent(Bool.self, forKey: .preparationEnabled) {
            preparationSeconds = legacyPrepEnabled ? decodedPrep : 0
        } else {
            preparationSeconds = decodedPrep
        }
        let decodedCooldown = max(0, try values.decodeIfPresent(Int.self, forKey: .cooldownSeconds) ?? 0)
        if let legacyCooldownEnabled = try values.decodeIfPresent(Bool.self, forKey: .cooldownEnabled) {
            cooldownSeconds = legacyCooldownEnabled ? decodedCooldown : 0
        } else {
            cooldownSeconds = decodedCooldown
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(name, forKey: .name)
        try container.encode(detail, forKey: .detail)
        try container.encode(work, forKey: .work)
        try container.encode(rest, forKey: .rest)
        try container.encode(rounds, forKey: .rounds)
        try container.encode(symbol, forKey: .symbol)
        try container.encode(preparationSeconds, forKey: .preparationSeconds)
        try container.encode(cooldownSeconds, forKey: .cooldownSeconds)
    }
}

enum EditableDuration: String, Identifiable {
    case work
    case rest
    case preparation
    case cooldown

    var id: String { rawValue }

    var title: String {
        switch self {
        case .work: "Work time"
        case .rest: "Rest time"
        case .preparation: "Preparation time"
        case .cooldown: "Cooldown time"
        }
    }

    var minimumSeconds: Int {
        switch self {
        case .work, .rest: 1
        case .preparation, .cooldown: 0
        }
    }
}
