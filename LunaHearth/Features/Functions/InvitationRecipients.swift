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
