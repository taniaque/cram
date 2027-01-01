import Foundation
import Testing
@testable import AlliesCore

@Test(arguments: [
    "https://example.org/team/amina.jpg",
    "https://images.example.co.uk:443/a%20b.png?w=400#top",
    "HTTPS://EXAMPLE.ORG/amina.jpg",
    "https://xn--bcher-kva.example/amina.webp",
    "https://notlinkedin.com/amina.jpg",
]) func aPublicPictureMayBeFetched(address: String) {
    #expect(PictureAddress.refusal(URL(string: address)) == nil)
}

@Test(arguments: [
    "http://example.org/amina.jpg", "ftp://example.org/amina.jpg", "file:///etc/passwd", "data:image/png;base64,AAAA",
    "https://owner:secret@example.org/amina.jpg", "https://example.org:8443/amina.jpg", "example.org/amina.jpg", "",
]) func anythingButAPlainSecureAddressIsRefused(address: String) {
    #expect(PictureAddress.refusal(URL(string: address))?.contains("https://") == true)
}

@Test(arguments: [
    "https://localhost/a.png", "https://127.0.0.1/a.png", "https://[::1]/a.png", "https://192.168.1.1/a.png",
    "https://2130706433/a.png", "https://0x7f.0x1/a.png", "https://printer.local/a.png", "https://printer.LOCAL./a.png",
    "https://nas/a.png", "https://wiki.corp/a.png", "https:///a.png",
]) func machinesAtHomeAreRefused(address: String) {
    #expect(PictureAddress.refusal(URL(string: address)) != nil)
}

@Test(arguments: ["https://media.licdn.com/a.jpg", "https://www.linkedin.com/in/amina", "https://LinkedIn.com./a.jpg"])
func linkedInIsRefusedByName(address: String) {
    #expect(PictureAddress.refusal(URL(string: address))?.hasPrefix("LinkedIn") == true)
}

@Test func anEndlessAddressIsRefused() {
    #expect(PictureAddress.refusal(URL(string: "https://example.org/" + String(repeating: "a", count: 3000))) != nil)
}
