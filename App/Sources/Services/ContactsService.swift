import AlliesCore
import Contacts
import Foundation

nonisolated final class ContactsService: @unchecked Sendable {
    enum ContactsError: Error { case denied, restricted }

    /// The people read from Contacts, and how many cards were left out for having no name.
    struct Import: Sendable {
        let candidates: [ImportCandidate]
        let unnamedCards: Int
    }

    func importCandidates() async throws -> Import {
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
                CNContactMiddleNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactNameSuffixKey as CNKeyDescriptor,
                CNContactNicknameKey as CNKeyDescriptor,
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
            var unnamedCards = 0
            try store.enumerateContacts(with: request) { contact, _ in
                if let candidate = Self.candidate(contact) {
                    candidates.append(candidate)
                } else if Self.hasSomeDetail(contact) {
                    unnamedCards += 1
                }
            }
            return Import(
                candidates: candidates.sorted {
                    $0.name.localizedStandardCompare($1.name) == .orderedAscending
                },
                unnamedCards: unnamedCards
            )
        }.value
    }

    private static func candidate(_ contact: CNContact) -> ImportCandidate? {
        let fullName = ContactName.full(
            given: contact.givenName, middle: contact.middleName, family: contact.familyName,
            suffix: contact.nameSuffix
        )
        let name = fullName.isEmpty ? contact.nickname.trimmingCharacters(in: .whitespacesAndNewlines) : fullName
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

    /// Whether a card without a name still has an email, a phone number or a company.
    private static func hasSomeDetail(_ contact: CNContact) -> Bool {
        !contact.emailAddresses.isEmpty
            || !contact.phoneNumbers.isEmpty
            || !contact.organizationName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
