import CramCore
import Contacts
import Foundation

nonisolated final class ContactsService: @unchecked Sendable {
    enum ContactsError: Error { case denied, restricted }

    func importCandidates() async throws -> [ImportCandidate] {
        if CNContactStore.authorizationStatus(for: .contacts) == .notDetermined {
            // A "Don't Allow" arrives as an error; the status below says the same in our own words.
            _ = try? await CNContactStore().requestAccess(for: .contacts)
        }
        switch CNContactStore.authorizationStatus(for: .contacts) {
        case .authorized: break
        case .restricted: throw ContactsError.restricted
        default: throw ContactsError.denied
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
                CNContactUrlAddressesKey as CNKeyDescriptor,
                CNContactBirthdayKey as CNKeyDescriptor,
                CNContactThumbnailImageDataKey as CNKeyDescriptor,
            ]
            let request = CNContactFetchRequest(keysToFetch: keys)
            var candidates: [ImportCandidate] = []
            try store.enumerateContacts(with: request) { contact, _ in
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
            emails: contact.emailAddresses.map { $0.value as String },
            phones: contact.phoneNumbers.map { $0.value.stringValue },
            linkedIn: linkedIn(in: contact),
            birthday: contact.birthday.flatMap { Birthday($0) },
            photo: contact.thumbnailImageData.flatMap(PhotoData.square)
        )
    }

    private static func linkedIn(in contact: CNContact) -> String {
        for entry in contact.socialProfiles {
            let profile = entry.value
            guard profile.service.lowercased() == "linkedin" else { continue }
            let url = profile.urlString.trimmingCharacters(in: .whitespacesAndNewlines)
            if !url.isEmpty { return url }
            let username = profile.username.trimmingCharacters(in: .whitespacesAndNewlines)
            if !username.isEmpty { return "https://www.linkedin.com/in/\(username)" }
        }
        let addresses = contact.urlAddresses.map { $0.value as String }
        return addresses.first { $0.lowercased().contains("linkedin.") } ?? ""
    }
}
