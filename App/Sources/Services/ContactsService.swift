import CramCore
import Contacts
import Foundation

nonisolated final class ContactsService: @unchecked Sendable {
    enum ContactsError: LocalizedError {
        case denied

        var errorDescription: String? {
            switch self {
            case .denied:
                "Cram needs Contacts access to import your network. Turn on Cram in System Settings > Privacy & Security > Contacts, then try again."
            }
        }
    }

    func importCandidates() async throws -> [ImportCandidate] {
        let status = CNContactStore.authorizationStatus(for: .contact)
        if status == .notDetermined {
            let granted = try await CNContactStore().requestAccess(for: .contact)
            guard granted else { throw ContactsError.denied }
        }
        guard CNContactStore.authorizationStatus(for: .contact) == .authorized else {
            throw ContactsError.denied
        }

        return try await Task.detached(priority: .userInitiated) {
            let store = CNContactStore()
            let keys: [CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactJobTitleKey as CNKeyDescriptor,
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
                CNContactSocialProfilesKey as CNKeyDescriptor,
            ]
            let request = CNContactFetchRequest(keysToFetch: keys)
            var candidates: [ImportCandidate] = []
            try store.enumerateContacts(from: request) { contact, _ in
                if let candidate = Self.candidate(contact) { candidates.append(candidate) }
            }
            return candidates.sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }.value
    }

    private static func candidate(_ contact: CNContact) -> ImportCandidate? {
        let name = [contact.givenName, contact.familyName]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        guard !name.isEmpty else { return nil }
        return ImportCandidate(
            name: name,
            role: contact.jobTitle,
            organisation: contact.organizationName,
            emails: contact.emailAddresses.compactMap { $0.value as? String },
            phones: contact.phoneNumbers.compactMap { $0.value.stringValue },
            linkedIn: linkedIn(in: contact)
        )
    }

    private static func linkedIn(in contact: CNContact) -> String {
        for profile in contact.socialProfiles {
            guard profile.service.lowercased() == "linkedin" else { continue }
            let url = profile.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
            if !url.isEmpty { return url }
            let username = profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
            if !username.isEmpty { return "https://www.linkedin.com/in/\(username)" }
        }
        return ""
    }
}
