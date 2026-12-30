import Foundation

/// Drawn portraits for some of the made-up people. They are nobody's likeness.
enum SamplePortraits {
    static let amina = portrait("""
        <rect width="256" height="256" fill="#D9C7B4"/>
        <circle cx="128" cy="104" r="74" fill="#231815"/>
        <rect x="108" y="140" width="40" height="60" fill="#6B4430"/>
        <ellipse cx="128" cy="262" rx="98" ry="76" fill="#E8B04A"/>
        <path d="M104 184 Q128 214 152 184 L152 170 L104 170Z" fill="#6B4430"/>
        <ellipse cx="128" cy="120" rx="44" ry="54" fill="#7C5038"/>
        <path d="M82 112 Q88 58 128 60 Q168 58 174 112 Q160 82 128 82 Q96 82 82 112Z" fill="#231815"/>
        """)

    static let mei = portrait("""
        <rect width="256" height="256" fill="#BFD3D6"/>
        <path d="M70 200 Q60 60 128 52 Q196 60 186 200Z" fill="#1E1B22"/>
        <rect x="110" y="140" width="36" height="60" fill="#DDB08C"/>
        <ellipse cx="128" cy="264" rx="94" ry="72" fill="#3C5A78"/>
        <path d="M106 188 Q128 216 150 188 L150 172 L106 172Z" fill="#DDB08C"/>
        <ellipse cx="128" cy="122" rx="42" ry="53" fill="#EBC3A0"/>
        <path d="M84 124 Q84 64 128 64 Q172 64 172 124 Q166 92 146 88 Q108 92 84 124Z" fill="#1E1B22"/>
        """)

    static let rafael = portrait("""
        <rect width="256" height="256" fill="#C9CFB8"/>
        <rect x="106" y="140" width="44" height="60" fill="#B98460"/>
        <ellipse cx="128" cy="262" rx="106" ry="74" fill="#F2F0EA"/>
        <path d="M100 190 Q128 222 156 190 L152 172 L104 172Z" fill="#B98460"/>
        <ellipse cx="128" cy="118" rx="45" ry="55" fill="#CB9670"/>
        <path d="M83 128 Q86 176 128 178 Q170 176 173 128 Q166 150 146 148 Q128 142 110 148 Q90 150 83 128Z" fill="#4A3226"/>
        <path d="M80 112 Q74 54 128 50 Q184 52 176 112 Q168 84 150 80 Q112 88 92 82 Q84 94 80 112Z" fill="#4A3226"/>
        """)

    static let grace = portrait("""
        <rect width="256" height="256" fill="#D8BFC4"/>
        <circle cx="128" cy="46" r="30" fill="#1D1412"/>
        <rect x="109" y="140" width="38" height="60" fill="#54331F"/>
        <ellipse cx="128" cy="262" rx="96" ry="74" fill="#4B7F6B"/>
        <path d="M104 186 Q128 214 152 186 L150 172 L106 172Z" fill="#54331F"/>
        <ellipse cx="128" cy="120" rx="43" ry="53" fill="#653E28"/>
        <path d="M84 116 Q84 62 128 60 Q172 62 172 116 Q158 80 128 80 Q98 80 84 116Z" fill="#1D1412"/>
        """)

    /// NSImage reads SVG, so a drawing can stand where a photo does.
    private static func portrait(_ shapes: String) -> Data {
        Data("""
        <svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="0 0 256 256">\(shapes)</svg>
        """.utf8)
    }
}
