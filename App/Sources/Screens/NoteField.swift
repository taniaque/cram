import Accessibility
import AppKit
import AlliesCore
import SwiftUI

struct NoteField: View {
    @Binding var text: String
    var placeholder: String
    var isFocused: Binding<Bool> = .constant(false)
    var label = "Note"
    /// The person the text belongs to, so each one keeps its own typing undo. Nil shares one stack.
    var undoKey: Person.ID?
    /// The date the owner chose to ignore, so it no longer stands out.
    var ignoredPhrase: String?
    /// Their names stand out like the date, unless they are ignored.
    var introductions: [Introduction] = []
    var onEscape: () -> Void = {}

    var body: some View {
        ZStack(alignment: .topLeading) {
            GrowingTextView(text: $text, isFocused: isFocused, label: label, undoKey: undoKey,
                            ignoredPhrase: ignoredPhrase, names: names, onEscape: onEscape)
                .frame(minHeight: 56, maxHeight: 190, alignment: .top)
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

    private var names: [NSRange] {
        introductions.filter { !$0.ignored }.map { NSRange($0.match.range, in: text) }
    }
}

private struct GrowingTextView: NSViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    var label: String
    var undoKey: Person.ID?
    var ignoredPhrase: String?
    var names: [NSRange]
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
        // A label from SwiftUI would stay on the container, which VoiceOver never visits.
        editor.setAccessibilityLabel(label)
        if editor.string != text {
            // Never assign over typing still on the stack: the next Command-Z would replay stale ranges.
            // A set within the same person (a saved note) clears it; a switch keeps each person's own stack.
            if !switched { coordinator.stack.removeAllActions() }
            editor.string = text
            container.invalidateIntrinsicContentSize()
            container.needsLayout = true
        }
        showUnderstood(in: editor)
    }

    func sizeThatFits(_ proposal: ProposedViewSize, nsView: EditorContainer, context: Context) -> CGSize? {
        let width = proposal.width ?? nsView.bounds.width
        return CGSize(width: width, height: min(190, nsView.measuredHeight(for: width)))
    }

    /// The words understood as a date or a name turn blue while they are written. The text itself
    /// stays plain.
    private func showUnderstood(in editor: NSTextView) {
        let whole = NSRange(location: 0, length: editor.string.utf16.count)
        editor.layoutManager?.removeTemporaryAttribute(.foregroundColor, forCharacterRange: whole)
        var understood = names
        if let match = FollowUpParser.parse(editor.string, today: model.today), match.phrase != ignoredPhrase {
            understood.append(NSRange(match.range, in: editor.string))
        }
        for range in understood where NSMaxRange(range) <= whole.length {
            editor.layoutManager?.addTemporaryAttributes(
                [.foregroundColor: NSColor(Palette.action)], forCharacterRange: range
            )
        }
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

        /// A note does not begin with a space, as when the name before it was "Amina: ".
        func textView(_ view: NSTextView, shouldChangeTextIn range: NSRange, replacementString new: String?) -> Bool {
            !(new == " " && view.string.isEmpty)
        }

        func undoManager(for view: NSTextView) -> UndoManager? { stack }
    }
}

private final class FocusReportingTextView: NSTextView {
    var onFocusChange: ((Bool) -> Void)?
    var onEscape: (() -> Void)?

    /// Escape in a text view would offer to complete the word; here it leaves the note.
    override func cancelOperation(_ sender: Any?) { onEscape?() }

    /// Tab goes on to the next control, as in any other field; Option-Tab still writes one.
    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(sender) }
    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(sender) }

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
        guard window != nil, focusRequested else { return }
        // SwiftUI is still putting the note in its place here, and would take the keyboard back.
        DispatchQueue.main.async { [weak self] in
            guard let self, focusRequested else { return }
            takeKeyboard()
        }
    }

    private func takeKeyboard() {
        guard let window, let textView, window.firstResponder !== textView else { return }
        window.makeFirstResponder(textView)
        // Only when the keyboard brings the focus; a click keeps the place that was clicked.
        textView.setSelectedRange(NSRange(location: textView.string.utf16.count, length: 0))
    }

    func setFocus(_ value: Bool) {
        // Only a new wish counts. Otherwise a redraw in the moment after a click would take the click back.
        guard value != focusRequested else { return }
        focusRequested = value
        guard let window, value != (window.firstResponder === textView) else { return }
        if value { takeKeyboard() } else { window.makeFirstResponder(nil) }
    }
}

struct FollowUpHint: View {
    @Environment(AppModel.self) private var model
    let text: String
    var notice: String?
    var announcesChanges = true
    @Binding var ignoredPhrase: String?

    var body: some View {
        let match = notice == nil ? FollowUpParser.parse(text, today: model.today) : nil
        let ignored = match != nil && match?.phrase == ignoredPhrase
        let message = notice ?? (ignored ? "No follow-up from this note" : words(for: match))
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(message)
                .font(.small)
                .foregroundStyle(match != nil && !ignored ? Palette.action : Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .modifier(LiveAnnouncement(message: message, enabled: announcesChanges && notice == nil))
            if let match {
                Button(ignored ? "Use it" : "Ignore") { ignoredPhrase = ignored ? nil : match.phrase }
                    .buttonStyle(.plain)
                    .font(.small)
                    .foregroundStyle(Palette.secondary)
                    .accessibilityLabel(ignored ? "Use this date" : "Ignore this date")
            }
        }
    }

    private func words(for match: FollowUpMatch?) -> String {
        guard let match else { return "Add “in 2 weeks” to set a follow-up" }
        return "Follow up on \(DueText.dateWithWeekday(match.day, today: model.today))"
    }
}

/// Lets VoiceOver read a line when it changes.
struct LiveAnnouncement: ViewModifier {
    let message: String
    var enabled = true

    func body(content: Content) -> some View {
        content.onChange(of: message) { _, new in
            if enabled, !new.isEmpty { AccessibilityNotification.Announcement(new).post() }
        }
    }
}
