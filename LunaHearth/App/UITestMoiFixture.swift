#if DEBUG
import Foundation

@MainActor enum UITestMoiFixture {
    /// Synthetic moi notebook, called exclusively for an in-memory UI test store.
    static func seed(_ repository: LocalHouseholdRepository) throws {
        if repository.household == nil { try repository.createHousehold(name: "Test home", owner: "Ravi", members: []) }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .current
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: .now) ?? .now }

        var hosted = MoiFunctionDraft()
        hosted.name = "Our housewarming"; hosted.kind = .housewarming; hosted.date = day(-20)
        hosted.place = "Madurai"; hosted.hostedByUs = true; hosted.currency = "INR"
        let housewarming = try repository.saveMoiFunction(hosted)
        for (name, village, relation, amount, gift) in [("Murugan", "Melur", "Uncle", "1001", ""),
                                                         ("Lakshmi", "Madurai", "Cousin", "501", "Silver lamp"),
                                                         ("Senthil", "Trichy", "Friend", "201", "")] {
            try repository.saveMoiEntry(MoiEntryDraft(name: name, village: village, relation: relation, amount: amount, giftItem: gift),
                                        functionID: housewarming)
        }

        var attended = MoiFunctionDraft()
        attended.name = "Kavya's wedding"; attended.kind = .wedding; attended.date = day(-90)
        attended.place = "Trichy"; attended.hostedByUs = false; attended.currency = "INR"
        let wedding = try repository.saveMoiFunction(attended)
        try repository.saveMoiEntry(MoiEntryDraft(name: "Senthil", village: "Trichy", amount: "501"), functionID: wedding)

        if let murugan = repository.moiPeople.first(where: { $0.name == "Murugan" }) {
            var person = MoiPersonDraft(murugan)
            person.hasNextFunction = true; person.nextFunctionDate = day(30); person.nextFunctionName = "Son's wedding"
            try repository.saveMoiPerson(person, editing: murugan.id)
        }
    }
}
#endif
