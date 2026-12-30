import AppKit
import SwiftUI

struct FlowField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    private let submit: (() -> Void)?

    init(_ title: String, text: Binding<String>, placeholder: String = "", label: String? = nil, onSubmit: (() -> Void)? = nil) {
        _text = text
        self.title = title
        self.placeholder = placeholder
        self.label = label
        self.submit = onSubmit
    }

    let title: String
    let placeholder: String
    let label: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !title.isEmpty {
                Text(title).font(.small).foregroundStyle(Palette.secondary)
            }
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.bodyText)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .focused($focused)
                .accessibilityLabel(label ?? (title.isEmpty ? placeholder : title))
                .onSubmit { submit?() }
        }
        .padding(.bottom, 5)
        .overlay(alignment: .bottom) {
            Rectangle().fill(focused ? Palette.action : Palette.line).frame(height: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FlowEditor: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    init(_ title: String, text: Binding<String>, placeholder: String) {
        _text = text
        self.title = title
        self.placeholder = placeholder
    }

    let title: String
    let placeholder: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.small).foregroundStyle(Palette.secondary)
            TextEditor(text: $text)
                .font(.bodyText)
                .foregroundStyle(Palette.ink)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 64, maxHeight: 120)
                // The editor keeps 5 points beside its text; the fields above it do not.
                .padding(.horizontal, -5)
                .focused($focused)
                .accessibilityLabel(title)
                .onKeyPress(.tab) { press in
                    if press.modifiers.contains(.shift) {
                        NSApp.keyWindow?.selectPreviousKeyView(nil)
                    } else {
                        NSApp.keyWindow?.selectNextKeyView(nil)
                    }
                    return .handled
                }
                .onKeyPress(characters: "\u{19}") {
                    NSApp.keyWindow?.selectPreviousKeyView(nil)
                    return .handled
                }
                .background {
                    Text(placeholder)
                        .font(.bodyText)
                        .foregroundStyle(Palette.secondary)
                        .opacity(text.isEmpty ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(!text.isEmpty)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .padding(.top, 7)
                }
        }
        .padding(.bottom, 5)
        .overlay(alignment: .bottom) {
            Rectangle().fill(focused ? Palette.action : Palette.line).frame(height: 1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat

    nonisolated func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .greatestFiniteMagnitude
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > 0, x + size.width > width {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width
            widest = max(widest, x)
            x += spacing
            rowHeight = max(rowHeight, size.height)
        }
        return CGSize(width: min(width, widest), height: y + rowHeight)
    }

    nonisolated func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        let width = bounds.width
        for subview in subviews {
            let size = subview.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: size.width, height: size.height))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
