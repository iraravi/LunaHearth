import Foundation

/// The few answers the planner asks for before suggesting a plan. Nothing here leaves the device.
struct PlannerAnswers: Equatable, Sendable {
    var kind: FunctionKind
    /// The family's own word when the kind is Other, for example "Retirement party".
    var kindLabel: String
    var people: PlannerCrowd = .medium
    var food: PlannerFood = .vegetarian
    var extras: Set<PlannerExtra> = []
    /// Anything else the family types. Untrusted text: bounded and never treated as instructions.
    var note = ""
    /// Whole days until the function; nil when the date is unknown or already past.
    var daysAway: Int?
}

enum PlannerCrowd: String, CaseIterable, Identifiable, Codable, Sendable {
    case small = "Under 50", medium = "50–150", large = "150–300", huge = "Over 300"
    var id: String { rawValue }
    /// A round number for servings when the family has not counted yet.
    var servings: Int {
        switch self { case .small: 40; case .medium: 100; case .large: 225; case .huge: 400 }
    }
    static func from(headCount: Int) -> PlannerCrowd? {
        switch headCount {
        case ..<1: nil
        case ..<50: .small
        case ..<150: .medium
        case ..<300: .large
        default: .huge
        }
    }
}

enum PlannerFood: String, CaseIterable, Identifiable, Codable, Sendable {
    case vegetarian = "Vegetarian meal", mixed = "Veg and non-veg", snacks = "Snacks and sweets", none = "No food"
    var id: String { rawValue }
}

enum PlannerExtra: String, CaseIterable, Identifiable, Codable, Sendable {
    case pooja = "Pooja or prayers", photos = "Photos and video", music = "Music", decoration = "Decoration",
         travel = "Guests from out of town", returnGifts = "Return gifts"
    var id: String { rawValue }
}

enum PlannerSection: String, CaseIterable, Identifiable, Sendable {
    case checklist = "Checklist", dayPlan = "Day plan", menu = "Menu", shopping = "Shopping"
    var id: String { rawValue }
    var symbol: String {
        switch self { case .checklist: "checklist"; case .dayPlan: "clock"; case .menu: "fork.knife"; case .shopping: "basket" }
    }
}

/// One line the family can keep or drop before anything is saved.
struct PlannerSuggestion: Identifiable, Equatable, Sendable {
    var id: String { "\(section.rawValue)|\(title.lowercased())" }
    let section: PlannerSection
    let title: String
    /// Checklist only: how many days before the function this should be done.
    var daysBefore: Int?
    /// Day plan only: minutes after midnight on the day.
    var minutes: Int?
}

struct PlannerResult: Equatable, Sendable {
    var suggestions: [PlannerSuggestion]
    var usedAI: Bool
    var message: String
}

enum FunctionPlannerRules {
    static let maxPerSection = 12
    static let maxTitle = 80
    static let maxNote = 300

    /// Ready-made plan for each kind of function; also used when on-device AI is not available.
    static func starter(_ answers: PlannerAnswers) -> [PlannerSuggestion] {
        var checklist: [(String, Int)] = [
            ("Fix the date and time", 90), ("Make the guest list", 75), ("Book the venue", 75),
            ("Send invitations", 30), ("Confirm who is coming", 7), ("Plan who helps with what", 7),
        ]
        var day: [(Int, String)] = [(7 * 60, "Family arrives and sets up"), (9 * 60, "Guests arrive"), (17 * 60, "Clean up and settle payments")]
        switch answers.kind {
        case .wedding:
            checklist += [("Book the caterer", 60), ("Book a photographer", 60), ("Buy wedding clothes and jewellery", 45),
                          ("Arrange rooms for family", 30), ("Book cars for the day", 20), ("Collect clothes after tailoring", 7)]
            day += [(8 * 60, "Bride and groom get ready"), (10 * 60, "Wedding ceremony"), (12 * 60 + 30, "Lunch"), (15 * 60, "Elders' blessings and photos")]
        case .engagement:
            checklist += [("Agree on the date with both families", 45), ("Buy rings", 30), ("Order sweets", 7)]
            day += [(10 * 60, "Ring ceremony"), (12 * 60 + 30, "Lunch")]
        case .housewarming:
            checklist += [("Clean the new house", 7), ("Buy a new stove or vessels for the first meal", 10), ("Check water and power", 3)]
            day += [(6 * 60, "Enter the house and boil milk"), (12 * 60 + 30, "Lunch")]
        case .babyShower:
            checklist += [("Buy bangles and gifts for the mother", 14), ("Plan the blessing ceremony", 14)]
            day += [(10 * 60, "Blessing ceremony"), (12 * 60 + 30, "Lunch")]
        case .naming:
            checklist += [("Choose the name", 21), ("Book the temple or hall", 30)]
            day += [(10 * 60, "Naming ceremony"), (12 * 60 + 30, "Lunch")]
        case .birthday:
            checklist += [("Order the cake", 5), ("Plan games or activities", 7), ("Buy decorations and balloons", 7)]
            day = [(16 * 60, "Set up decorations"), (17 * 60 + 30, "Guests arrive"), (18 * 60 + 30, "Cake cutting"),
                   (19 * 60 + 30, "Dinner"), (21 * 60, "Clean up and settle payments")]
        case .milestoneBirthday:
            checklist += [("Plan the ceremony with elders", 45), ("Make a photo slideshow", 14), ("Order a cake", 5)]
            day += [(10 * 60, "Ceremony"), (12 * 60 + 30, "Lunch"), (15 * 60, "Speeches and photos")]
        case .earPiercing, .comingOfAge:
            checklist += [("Book the temple or hall", 30), ("Buy new clothes", 14)]
            day += [(10 * 60, "Ceremony"), (12 * 60 + 30, "Lunch")]
        case .condolence:
            checklist = [("Inform close family and friends", 0), ("Arrange the prayer meeting", 2), ("Arrange food for visitors", 1)]
            day = [(9 * 60, "Prayers"), (12 * 60, "Simple meal for visitors")]
        case .other:
            checklist += [("Decide the programme", 21)]
            day += [(10 * 60, "Main programme"), (12 * 60 + 30, "Lunch")]
        }
        if answers.food != .none && ![.condolence, .wedding].contains(answers.kind) { checklist.append(("Book the caterer or cooks", 45)) }
        for extra in PlannerExtra.allCases where answers.extras.contains(extra) {
            switch extra {
            case .pooja: checklist.append(("Book the priest", 30)); day.insert((6 * 60 + 30, "Pooja"), at: 0)
            case .photos: checklist.append(("Book a photographer", 45))
            case .music: checklist.append(("Book music or a sound system", 30))
            case .decoration: checklist.append(("Book flowers and decoration", 21))
            case .travel: checklist += [("Book rooms for out-of-town guests", 30), ("Arrange pickup from station or airport", 7)]
            case .returnGifts: checklist.append(("Buy return gifts", 14)); day.append((16 * 60, "Hand out return gifts"))
            }
        }
        var menu: [String] = []
        var shopping = ["Plates and cups", "Drinking water", "Flowers", "Garbage bags"]
        switch answers.food {
        case .vegetarian:
            menu = ["Welcome drink", "Sweet", "Rice", "Dal", "Two vegetable dishes", "Curd", "Pickle and papad"]
        case .mixed:
            menu = ["Welcome drink", "Sweet", "Rice or biryani", "Chicken or mutton curry", "Vegetable dish", "Dal", "Raita"]
        case .snacks:
            menu = ["Tea and coffee", "Two snacks", "Sweets"]; shopping += ["Tea and coffee", "Snack boxes"]
        case .none: break
        }
        if answers.extras.contains(.pooja) { shopping += ["Pooja items", "Fruits", "Coconuts", "Camphor and agarbatti"] }
        if answers.extras.contains(.returnGifts) { shopping.append("Return gift bags") }
        if answers.kind == .housewarming { shopping += ["Milk", "Rice and jaggery"] }
        if answers.kind == .milestoneBirthday { shopping.append("Candles") }
        if answers.kind == .birthday { shopping += ["Candles", "Balloons", "Party hats"] }

        let suggestions = unique(checklist.map { PlannerSuggestion(section: .checklist, title: $0.0, daysBefore: $0.1) })
            + unique(day.sorted { $0.0 < $1.0 }.map { PlannerSuggestion(section: .dayPlan, title: $0.1, minutes: $0.0) })
            + unique(menu.map { PlannerSuggestion(section: .menu, title: $0) })
            + unique(shopping.map { PlannerSuggestion(section: .shopping, title: $0) })
        return fitted(suggestions, daysAway: answers.daysAway)
    }

    /// Trims, caps and de-duplicates generated lines so model output can never flood a list.
    static func cleaned(_ suggestions: [PlannerSuggestion], daysAway: Int?) -> [PlannerSuggestion] {
        let tidy = suggestions.compactMap { item -> PlannerSuggestion? in
            let title = item.title.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            guard title.count >= 2, title.count <= maxTitle, title.contains(where: \.isLetter) else { return nil }
            var copy = PlannerSuggestion(section: item.section, title: title)
            if item.section == .checklist { copy.daysBefore = item.daysBefore.map { min(max($0, 0), 365) } }
            if item.section == .dayPlan { guard let minutes = item.minutes, (0..<(24 * 60)).contains(minutes) else { return nil }; copy.minutes = minutes }
            return copy
        }
        let grouped = PlannerSection.allCases.flatMap { section in
            unique(tidy.filter { $0.section == section }).prefix(maxPerSection)
        }
        return fitted(Array(grouped), daysAway: daysAway)
    }

    /// Drops lines already on the function's lists, compared without case or extra spaces.
    static func removingExisting(_ suggestions: [PlannerSuggestion], existing: [PlannerSection: [String]]) -> [PlannerSuggestion] {
        suggestions.filter { item in !(existing[item.section] ?? []).contains { key($0) == key(item.title) } }
    }

    /// The due date for a checklist line: that many days before, but never before today.
    static func dueDay(daysBefore: Int, functionDay: String, today: String) -> String {
        guard let away = FunctionRules.daysBetween(today, functionDay), away > daysBefore,
              let date = civil(functionDay) else { return today }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .gmt
        guard let due = calendar.date(byAdding: .day, value: -daysBefore, to: date) else { return today }
        let parts = calendar.dateComponents([.year, .month, .day], from: due)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func boundedNote(_ text: String) -> String {
        String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(maxNote))
    }

    static func timeLabel(_ minutes: Int) -> String { FunctionRules.timeLabel(minutes) }

    // MARK: Helpers

    /// Checklist lines that are already late are kept but moved to "as soon as possible" (0 days before).
    private static func fitted(_ suggestions: [PlannerSuggestion], daysAway: Int?) -> [PlannerSuggestion] {
        guard let daysAway else { return suggestions }
        return suggestions.map { item in
            guard item.section == .checklist, let before = item.daysBefore, before > daysAway else { return item }
            var copy = item; copy.daysBefore = max(0, daysAway - 1); return copy
        }
    }

    private static func unique(_ items: [PlannerSuggestion]) -> [PlannerSuggestion] {
        var seen = Set<String>()
        return items.filter { seen.insert("\($0.section.rawValue)|\(key($0.title))").inserted }
    }

    static func key(_ text: String) -> String {
        text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func civil(_ key: String) -> Date? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .gmt
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
    }
}

protocol FunctionPlannerService: Sendable {
    func plan(_ answers: PlannerAnswers) async -> PlannerResult
}
