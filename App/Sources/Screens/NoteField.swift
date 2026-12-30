import AppKit
import CramCore
import SwiftUI

struct NoteField: View {
    @Binding var text: String
    var placeholder: String
    var isFocused: Binding<Bool> = .constant(false)

    var body: some View {
        ZStack(alignment: .topLeading) {
            GrowingTextView(text: $text, isFocused: isFocused)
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
    @Binding var isFocused: Bool

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> EditorContainer {
        let container = EditorContainer()
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let editor = NSTextView(frame: .zero)
        editor.isRichText = false
        editor.drawsBackground = false
        editor.font = .systemFont(ofSize: 16)
        editor.textColor = NSColor(Palette.ink)
        editor.insertionPointColor = NSColor(Palette.action)
        editor.delegate = context.coordinator
        editor.textContainerInset = NSSize(width: 0, height: 2)
        editor.textContainer?.widthTracksTextView = true
        editor.textContainer?.lineFragmentPadding = 0
        editor.textContainer?.containerSize = NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude)
        editor.isHorizontallyResizable = false
        editor.isVerticallyResizable = true
        editor.autoresizingMask = [.width]
        editor.minSize = NSSize(width: 0, height: 56)
        editor.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        scrollView.documentView = editor
        container.scrollView = scrollView
        container.textView = editor
        container.addSubview(scrollView)
        context.coordinator.container = container
        return container
    }

    func updateNSView(_ container: EditorContainer, context: Context) {
        context.coordinator.parent = self
        container.setFocus(isFocused)
        guard let editor = container.textView, editor.string != text else { return }
        context.coordinator.undoManager.removeAllActions()
        editor.string = text
        container.invalidateIntrinsicContentSize()
        container.needsLayout = true
    }

    func sizeThatFits(_ proposal: ProposedSize, nsView: EditorContainer, context: Context) -> CGSize? {
        let width = proposal.width ?? nsView.bounds.width
        return CGSize(width: width, height: min(190, nsView.measuredHeight(for: width)))
    }

    static func dismantleNSView(_ container: EditorContainer, coordinator: Coordinator) {
        container.textView?.delegate = nil
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: GrowingTextView
        weak var container: EditorContainer?
        let undoManager = UndoManager()

        init(parent: GrowingTextView) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            parent.text = editor.string
            container?.invalidateIntrinsicContentSize()
            container?.needsLayout = true
        }

        func textDidBeginEditing(_ notification: Notification) {
            parent.isFocused = true
        }

        func textDidEndEditing(_ notification: Notification) {
            parent.isFocused = false
        }

        func undoManager(for view: NSTextView) -> UndoManager? { undoManager }
    }
}

private final class EditorContainer: NSView {
    weak var scrollView: NSScrollView?
    weak var textView: NSTextView?
    private var focusRequested = false
    private var lastWidth: CGFloat = 0

    override var intrinsicContentSize: NSSize {
        NSSize(width: -1, height: min(190, measuredHeight(for: bounds.width)))
    }

    func measuredHeight(for width: CGFloat) -> CGFloat {
        guard let textView, width > 0 else { return 56 }
        textView.frame.size.width = width
        textView.sizeToFit()
        return max(56, ceil(textView.frame.height))
    }

    override func layout() {
        super.layout()
        scrollView?.frame = bounds
        textView?.frame = NSSize(width: bounds.width, height: measuredHeight(for: bounds.width))
        if lastWidth != bounds.width {
            lastWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window != nil, focusRequested { window?.makeFirstResponder(textView) }
    }

    func setFocus(_ value: Bool) {
        focusRequested = value
        guard let window else { return }
        if value {
            window.makeFirstResponder(textView)
        } else if window.firstResponder === textView {
            window.makeFirstResponder(nil)
        }
    }
}

struct FollowUpHint: View {
    let text: String
    var notice: String?

    var body: some View {
        Text(notice ?? text)
            .font(.small)
            .foregroundStyle(notice == nil && text.hasPrefix("Follow up on ") ? Palette.action : Palette.secondary)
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
