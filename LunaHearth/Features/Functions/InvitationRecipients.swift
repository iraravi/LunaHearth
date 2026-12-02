import ContactsUI
import SwiftUI

/// Opens the iPhone's contact picker. Only the people tapped are given to the app; it never asks
/// to read the whole address book.
struct ContactsPickerPresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let picked: ([GuestDraft]) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ host: UIViewController, context: Context) {
        context.coordinator.parent = self
        guard isPresented, host.presentedViewController == nil else { return }
        let picker = CNContactPickerViewController()
        picker.delegate = context.coordinator
        picker.displayedPropertyKeys = [CNContactPhoneNumbersKey]
        DispatchQueue.main.async { host.present(picker, animated: true) }
    }

    @MainActor final class Coordinator: NSObject, @preconcurrency CNContactPickerDelegate {
        var parent: ContactsPickerPresenter
        init(_ parent: ContactsPickerPresenter) { self.parent = parent }

        func contactPicker(_ picker: CNContactPickerViewController, didSelect contacts: [CNContact]) {
            let drafts = contacts.compactMap { contact -> GuestDraft? in
                let name = [contact.givenName, contact.familyName].filter { !$0.isEmpty }.joined(separator: " ")
                let fallback = contact.organizationName
                guard !(name.isEmpty ? fallback : name).isEmpty else { return nil }
                var draft = GuestDraft()
                draft.name = String((name.isEmpty ? fallback : name).prefix(FunctionRules.maxText))
                draft.phone = String((contact.phoneNumbers.first?.value.stringValue ?? "").prefix(FunctionRules.maxPhone))
                draft.group = .person
                return draft
            }
            parent.picked(drafts)
            parent.isPresented = false
        }

        func contactPickerDidCancel(_ picker: CNContactPickerViewController) { parent.isPresented = false }
    }
}

/// Pick guests already on the list who have not been sent the invitation yet.
struct GuestPickerSheet: View {
    let functionID: UUID
    @Binding var selection: Set<UUID>
    @Environment(LocalHouseholdRepository.self) private var repository
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let guests = repository.functionGuests.filter { $0.functionID == functionID }
            .compactMap { guest in repository.contact(guest.contactID).map { (guest, $0) } }
            .sorted { $0.1.name.localizedStandardCompare($1.1.name) == .orderedAscending }
        NavigationStack {
            List {
                if guests.isEmpty { Text("No guests yet. Choose from Contacts instead.").foregroundStyle(.secondary) }
                ForEach(guests, id: \.0.id) { guest, person in
                    Button {
                        if selection.contains(guest.id) { selection.remove(guest.id) } else { selection.insert(guest.id) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(person.name).foregroundStyle(.primary)
                                if let sent = guest.invitedAt {
                                    Text("Sent \(sent.formatted(date: .abbreviated, time: .omitted))").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            Image(systemName: selection.contains(guest.id) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(AppTheme.accent).font(.title3)
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("invite.pickGuest.\(person.name)")
                        .accessibilityAddTraits(selection.contains(guest.id) ? .isSelected : [])
                }
            }
            .navigationTitle("Guests").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.accessibilityIdentifier("invite.pickGuest.done") }
                ToolbarItem(placement: .topBarLeading) {
                    Button(selection.count == guests.count ? "None" : "All") {
                        selection = selection.count == guests.count ? [] : Set(guests.map(\.0.id))
                    }
                }
            }
        }
    }
}
