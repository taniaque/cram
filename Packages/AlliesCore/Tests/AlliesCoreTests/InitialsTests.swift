import Testing
@testable import AlliesCore

@Test(arguments: [
    ("Amina Okello", "AO"), ("  mei   tanaka ", "MT"), ("Rafael de la Costa", "RC"),
    ("Priti", "P"), ("Élodie Åberg", "ÉÅ"), ("", "?"), ("   ", "?"),
])
func initials(name: String, expected: String) {
    #expect(Initials.from(name) == expected)
}
