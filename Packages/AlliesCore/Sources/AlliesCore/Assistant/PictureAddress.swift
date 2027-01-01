import Foundation

/// Which addresses Allies fetches a picture from: public sites, over a secure connection.
///
/// A name that secretly points at a machine at home gets no further than this. The secure connection
/// needs a certificate for the name, and that machine has none.
public enum PictureAddress {
    /// No picture may be larger than this.
    public static let largest = 10 * 1024 * 1024

    private static let closedSites = ["linkedin.com", "linkedin.cn", "licdn.com", "lnkd.in"]
    private static let privateNames = ["localhost", "local", "internal", "lan", "home", "corp", "intranet", "arpa", "onion"]

    /// Why Allies does not go there, in words for the assistant, or nil if it does.
    public static func refusal(_ url: URL?) -> String? {
        guard let url, url.absoluteString.utf8.count <= 2000, url.scheme?.lowercased() == "https",
              url.user == nil, url.password == nil, url.port == nil || url.port == 443
        else { return "Give the picture's own address, beginning with https://." }
        var host = (url.host ?? "").lowercased()
        while host.hasSuffix(".") { host.removeLast() }
        if closedSites.contains(where: { host == $0 || host.hasSuffix("." + $0) }) {
            return "LinkedIn does not allow its pictures to be fetched. Look on the person's own or their employer's site."
        }
        // Numbers in any spelling, such as 127.0.0.1, 0x7f.1 or [::1], do not end in a name.
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count > 1, let last = labels.last, last.first?.isLetter == true, !host.contains(":"),
              !privateNames.contains(String(last))
        else { return "Allies fetches pictures from public sites only." }
        return nil
    }
}
