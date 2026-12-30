import CramCore
import Contacts
import Foundation

nonisolated final class ContactsService: @unchecked Sendable {
    private let store = CNContactStore()

    enum ContactsError: LocalizedError {
        case denied

        var errorDescription: String? {
            switch self {
            case .denied:
                "Cram needs Contacts access to import your network. Turn on Cram in System Settings › Privacy & Security › Contacts, then try again."
            }
        }
    }

    func importCandidates() async throws -> [ImportCandidate] {
        let status = CNContactStore.authorizationStatus(for: .contact)
        if status == .notDetermined {
            let granted = try await store.requestAccess(for: .contact)
            guard granted else { throw ContactsError.denied }
        }
        guard CNContactStore.authorizationStatus(for: .contact) == .authorized else {
            throw ContactsError.denied
        }

        return try await Task.detached(priority: .userInitiated) {
            let keys: [CNKeyDescriptor] = [
                CNContactGivenNameKey as CNKeyDescriptor,
                CNContactFamilyNameKey as CNKeyDescriptor,
                CNContactMiddleNameKey as CNKeyDescriptor,
                CNContactJobTitleKey as CNKeyDescriptor,
                CNContactOrganizationNameKey as CNKeyDescriptor,
                CNContactEmailAddressesKey as CNKeyDescriptor,
                CNContactPhoneNumbersKey as CNKeyDescriptor,
                CNContactURLAddressesKey as CNKeyDescriptor,
            ]
            let contacts = try self.store.unifiedContacts(
                matching: NSPredicate(format: "givenName != nil OR familyName != nil"), keysToFetch: keys
            )
            return contacts.compactMap(Self.candidate).sorted {
                $0.name.localizedStandardCompare($1.name) == .orderedAscending
            }
        }.value
    }

    private static func candidate(_ contact: CNContact) -> ImportCandidate? {
        let name = [contact.givenName, contact.middleName, contact.familyName]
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
            linkedIn: contact.urlAddresses.compactMap { $0.value as? String }.first(where: isLinkedIn) ?? ""
        )
    }

    private static func isLinkedIn(_ value: String) -> Bool {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return false }
        let withoutScheme = text.range(of: "://").map { String(text[$0.upperBound...]) } ?? text
        let host = withoutScheme.split(separator: "/").first.map(String.init) ?? ""
        let lower = host.lowercased()
        if lower.hasPrefix("www.") { return isLinkedInHost(String(lower.dropFirst(4))) }
        return isLinkedInHost(lower)
    }

    private static func isLinkedInHost(_ host: String) -> Bool {
        host == "linkedin.com" || (host.hasPrefix("linkedin.") && String(host.dropFirst("linkedin.".count)).contains("."))
    }
}
