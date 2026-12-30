import CramCore
import SwiftUI

struct NoteField: View {
    @Binding var text: String
    var placeholder: String

    var body: some View {
        ZStack(alignment: .topLeading) {
            GrowingTextView(text: $text)
                .frame(minHeight: 56, maxHeight: 190)
                .font(.note)
                .foregroundStyle(Palette.ink)
                .accessibilityLabel(placeholder)
            if text.isEmpty {
                Text(placeholder)
                    .font(.note)
                    .foregroundStyle(Palette.secondary)
                    .padding(.top, 2)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }
}

private struct GrowingTextView: NSViewRepresentable {
    @Binding var text: String

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> EditorContainer {
        let container = EditorContainer()
        let editor = NSTextView()
        editor.isRichText = false
        editor.drawsBackground = false
        editor.font = .systemFont(ofSize: 16)
        editor.textColor = NSColor(Palette.ink)
        editor.insertionPointColor = NSColor(Palette.action)
        editor.delegate = context.coordinator
        editor.textContainerInset = NSSize(width: 0, height: 2)
        editor.textContainer?.widthTracksTextView = true
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.minSize = NSSize(width: 0, height: 56)
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        container.addSubview(editor)
        container.textView = editor
        return container
    }

    func updateNSView(_ container: EditorContainer, context: Context) {
        context.coordinator.parent = self
        guard container.textView?.string != text else { return }
        container.textView?.string = text
        container.invalidateIntrinsicContentSize()
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: GrowingTextView
        init(parent: GrowingTextView) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            parent.text = editor.string
            (editor.superview as? EditorContainer)?.invalidateIntrinsicContentSize()
        }
    }
}

private final class EditorContainer: NSView {
    weak var textView: NSTextView?

    override var intrinsicContentSize: NSSize {
        guard let textView, let container = textView.textContainer,
              let manager = textView.layoutManager else { return NSSize(width: -1, height: 56) }
        manager.ensureLayout(for: container)
        let height = max(56, ceil(manager.usedRect(for: container).height) + 4)
        return NSSize(width: -1, height: min(190, height))
    }

    override func layout() {
        super.layout()
        textView?.frame = bounds
        textView?.minSize = NSSize(width: 0, height: bounds.height)
    }
}

struct FollowUpHint: View {
    let text: String
    var notice: String?

    var body: some View {
        Text(notice ?? text)
            .font(.small)
            .foregroundStyle(notice == nil ? Palette.action : Palette.secondary)
            .fixedSize(horizontal: false, vertical: true)
            .modifier(LiveAnnouncement(message: notice ?? text))
    }
}

private struct LiveAnnouncement: ViewModifier {
    let message: String
    @State private var previous: String?

    func body(content: Content) -> some View {
        content.onChange(of: message, initial: true) { _, new in
            if let previous, previous != new {
                AccessibilityNotification.Announcement(new).perform()
            }
            previous = new
        }
    }
}
