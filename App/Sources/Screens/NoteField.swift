import Accessibility
import AppKit
import CramCore
import SwiftUI

struct NoteField: View {
    @Binding var text: String
    var placeholder: String
    var isFocused: Binding<Bool> = .constant(false)
    var label = "Note"
    /// The person the text belongs to, so each one keeps its own typing undo. Nil shares one stack.
    var undoKey: Person.ID?
    /// The date the owner chose to ignore, so it no longer stands out.
    var ignoredRange: NSRange?
    var onEscape: () -> Void = {}

    var body: some View {
        ZStack(alignment: .topLeading) {
            GrowingTextView(text: $text, isFocused: isFocused, undoKey: undoKey,
                            ignoredRange: ignoredRange, onEscape: onEscape)
                .frame(minHeight: 56, maxHeight: 190)
                .font(.note)
                .foregroundStyle(Palette.ink)
                .accessibilityLabel(label)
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
    var undoKey: Person.ID?
    var ignoredRange: NSRange?
    var onEscape: () -> Void
    @Environment(AppModel.self) private var model

    func makeCoordinator() -> Coordinator { Coordinator(parent: self) }

    func makeNSView(context: Context) -> EditorContainer {
        let container = EditorContainer()
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.autohidesScrollers = true
        scrollView.hasHorizontalScroller = false
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let editor = FocusReportingTextView(frame: .zero)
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
        editor.onFocusChange = { [weak coordinator = context.coordinator] focused in
            coordinator?.parent.isFocused = focused
        }
        editor.onEscape = { [weak coordinator = context.coordinator] in coordinator?.parent.onEscape() }

        scrollView.documentView = editor
        container.scrollView = scrollView
        container.textView = editor
        container.addSubview(scrollView)
        context.coordinator.container = container
        return container
    }

    func updateNSView(_ container: EditorContainer, context: Context) {
        let coordinator = context.coordinator
        let switched = coordinator.parent.undoKey != undoKey
        coordinator.parent = self
        container.setFocus(isFocused)
        guard let editor = container.textView else { return }
        if editor.string != text {
            // Never assign over typing still on the stack: the next Command-Z would replay stale ranges.
            // A set within the same person (a saved note) clears it; a switch keeps each person's own stack.
            if !switched { coordinator.stack.removeAllActions() }
            editor.string = text
            container.invalidateIntrinsicContentSize()
            container.needsLayout = true
        }
        showFollowUp(in: editor)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: EditorContainer, context: Context) -> CGSize? {
        let width = proposal.width ?? nsView.bounds.width
        return CGSize(width: width, height: min(190, nsView.measuredHeight(for: width)))
    }

    /// The words understood as a date turn blue while they are written. The text itself stays plain.
    private func showFollowUp(in editor: NSTextView) {
        let whole = NSRange(location: 0, length: editor.string.utf16.count)
        editor.layoutManager?.removeTemporaryAttribute(.foregroundColor, forCharacterRange: whole)
        guard let match = FollowUpParser.parse(editor.string, today: model.today) else { return }
        let range = NSRange(match.range, in: editor.string)
        guard range != ignoredRange else { return }
        editor.layoutManager?.addTemporaryAttributes(
            [.foregroundColor: NSColor(Palette.action)], forCharacterRange: range
        )
    }

    static func dismantleNSView(_ container: EditorContainer, coordinator: Coordinator) {
        container.textView?.delegate = nil
        let editor = container.textView as? FocusReportingTextView
        editor?.onFocusChange = nil
        editor?.onEscape = nil
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: GrowingTextView
        weak var container: EditorContainer?
        private var stacks: [Person.ID: UndoManager] = [:]
        private let sharedStack = UndoManager()

        init(parent: GrowingTextView) { self.parent = parent }

        /// The stack for the person whose text is showing, so typing undo survives switching persons.
        var stack: UndoManager {
            guard let key = parent.undoKey else { return sharedStack }
            if let stack = stacks[key] { return stack }
            let stack = UndoManager()
            stacks[key] = stack
            return stack
        }

        func textDidChange(_ notification: Notification) {
            guard let editor = notification.object as? NSTextView else { return }
            parent.text = editor.string
            container?.invalidateIntrinsicContentSize()
            container?.needsLayout = true
        }

        func undoManager(for view: NSTextView) -> UndoManager? { stack }
    }
}

private final class FocusReportingTextView: NSTextView {
    var onFocusChange: ((Bool) -> Void)?
    var onEscape: (() -> Void)?

    /// Escape in a text view would offer to complete the word; here it leaves the note.
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    override func becomeFirstResponder() -> Bool {
        guard super.becomeFirstResponder() else { return false }
        reportFocus()
        return true
    }

    override func resignFirstResponder() -> Bool {
        guard super.resignFirstResponder() else { return false }
        reportFocus()
        return true
    }

    private func reportFocus() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            onFocusChange?(window?.firstResponder === self)
        }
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
        textView?.frame.size = NSSize(width: bounds.width, height: measuredHeight(for: bounds.width))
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
        guard let window, value != (window.firstResponder === textView) else { return }
        if value {
            window.makeFirstResponder(textView)
            // Only when the keyboard brings the focus; a click keeps the place that was clicked.
            textView?.setSelectedRange(NSRange(location: textView?.string.utf16.count ?? 0, length: 0))
        } else {
            window.makeFirstResponder(nil)
        }
    }
}

struct FollowUpHint: View {
    @Environment(AppModel.self) private var model
    let text: String
    var notice: String?
    @Binding var ignoredRange: NSRange?

    private var match: FollowUpMatch? { FollowUpParser.parse(text, today: model.today) }
    private var range: NSRange? { match.map { NSRange($0.range, in: text) } }
    private var ignored: Bool { range != nil && range == ignoredRange }
    private var message: String {
        if let notice { return notice }
        if ignored { return "No follow-up from this note" }
        if let day = match?.day {
            return "Follow up on \(DueText.date(day, today: model.today, locale: Locale(identifier: "en_GB")))"
        }
        return "Add “in 2 weeks” to set a follow-up"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(message)
                .font(.small)
                .foregroundStyle(notice == nil && match != nil && !ignored ? Palette.action : Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(LiveAnnouncement(message: message))
            if notice == nil, match != nil {
                Button(ignored ? "Use it" : "Ignore") {
                    ignoredRange = ignored ? nil : range
                }
                .buttonStyle(.plain)
                .font(.small)
                .foregroundStyle(Palette.secondary)
            }
        }
        .onChange(of: range) { _, new in
            if ignoredRange != nil, ignoredRange != new { ignoredRange = nil }
        }
    }
}

private struct LiveAnnouncement: ViewModifier {
    let message: String

    func body(content: Content) -> some View {
        content.onChange(of: message) { _, new in
            AccessibilityNotification.Announcement(new).post()
        }
    }
}
