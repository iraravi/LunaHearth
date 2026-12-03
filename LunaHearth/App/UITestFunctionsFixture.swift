#if DEBUG
import Foundation

@MainActor enum UITestFunctionsFixture {
    /// Synthetic functions and moi, called exclusively for an in-memory UI test store.
    static func seed(_ repository: LocalHouseholdRepository) throws {
        if repository.household == nil { try repository.createHousehold(name: "Test home", owner: "Ravi", members: []) }
        var calendar = Calendar(identifier: .gregorian); calendar.timeZone = .current
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: .now) ?? .now }

        var hosted = FunctionDraft()
        hosted.name = "Our housewarming"; hosted.kind = .housewarming; hosted.date = day(-20)
        hosted.venue = "Madurai"; hosted.hostedByUs = true; hosted.currency = "INR"; hosted.showInCalendar = false
        let housewarming = try repository.saveFunction(hosted)
        for (name, village, relation, amount, gift) in [("Murugan", "Melur", "Uncle", "1001", ""),
                                                         ("Lakshmi", "Madurai", "Cousin", "501", "Silver lamp"),
                                                         ("Senthil", "Trichy", "Friend", "201", "")] {
            try repository.saveMoiEntry(MoiEntryDraft(name: name, village: village, relation: relation, amount: amount, currency: "INR", giftItem: gift),
                                        functionID: housewarming)
        }

        var attended = FunctionDraft()
        attended.name = "Kavya's wedding"; attended.kind = .wedding; attended.date = day(-90)
        attended.venue = "Trichy"; attended.hostedByUs = false; attended.currency = "INR"; attended.showInCalendar = false
        let wedding = try repository.saveFunction(attended)
        try repository.saveMoiEntry(MoiEntryDraft(name: "Senthil", village: "Trichy", amount: "501", currency: "INR"), functionID: wedding)

        if let murugan = repository.functionContacts.first(where: { $0.name == "Murugan" }) {
            var person = ContactDraft(murugan)
            person.hasNextFunction = true; person.nextFunctionDate = day(30); person.nextFunctionName = "Son's wedding"
            try repository.saveContact(person, editing: murugan.id)
        }

        var planned = FunctionDraft()
        planned.name = "Priya's wedding"; planned.kind = .wedding; planned.date = day(45); planned.hasTime = true
        planned.time = calendar.date(bySettingHour: 7, minute: 30, second: 0, of: day(45)) ?? day(45)
        planned.venue = "Sri Meenakshi Hall"; planned.hosts = "Ravi & Meena"; planned.currency = "INR"
        planned.budget = "500000"; planned.returnGiftsPlanned = "150"
        let priya = try repository.saveFunction(planned)
        try repository.saveGuest(GuestDraft(name: "Murugan", village: "Melur", status: .confirmed, headCount: 4), functionID: priya)
        try repository.saveGuest(GuestDraft(name: "Anitha", village: "Chennai", status: .invited, headCount: 2), functionID: priya)
        try repository.saveVendor(VendorDraft(role: .caterer, name: "Annapoorna Caterers", agreed: "180000", advance: "50000"), functionID: priya)
        try repository.savePlanItem(PlanItemDraft(time: calendar.date(bySettingHour: 7, minute: 30, second: 0, of: .now) ?? .now, title: "Muhurtham"), functionID: priya)
        var job = EntryDraft(kind: .task, title: "Book nadaswaram")
        job.functionID = priya
        try repository.add(job)
        try repository.saveWish(title: "Silver kuthuvilakku", functionID: priya)
        try repository.saveWish(title: "Brass pooja set", functionID: priya)
    }

    /// A synthetic invitation, as if a friend had sent the file in a message.
    static var receivedInvitation: InvitationPayload {
        let day = HouseholdDay(Calendar.current.date(byAdding: .day, value: 12, to: .now) ?? .now).key
        return InvitationPayload(id: UUID(uuidString: "6F1C8A52-4D1B-4E7E-9E55-2B0D7A1C9F31") ?? UUID(), name: "Kumar's housewarming",
                                 kind: .housewarming, customKind: nil, day: day, startMinutes: 6 * 60 + 30, venue: "12 Gandhi Street, Madurai",
                                 hosts: "Kumar & Devi", headline: nil, message: nil, style: .thoranam, palette: .turmericGreen,
                                 language: .english, replyPhone: "+91 98400 12345", guests: nil, menu: ["Sakkarai pongal", "Vadai", "Kesari"],
                                 gifts: nil, dayPlan: [InvitationPlanLine(minutes: 390, title: "Pooja"), InvitationPlanLine(minutes: 480, title: "Breakfast")],
                                 showsAppNote: true, ownFlyer: false, flyer: nil,
                                 replyBox: "0f1e2d3c4b5a69788796a5b4c3d2e1f0",
                                 replyKey: InvitationReplyRules.publicKey(for: Data(repeating: 7, count: 32)))
    }
}
#endif
