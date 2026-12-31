import SwiftUI
import AppKit

// One diff line as a non-editable, selectable NSTextView that auto-sizes its
// height to wrapped content and reports character-range selections back up.
final class AutoTextView: NSTextView {
    private var lastLaidOutWidth: CGFloat = -1

    override var intrinsicContentSize: NSSize {
        guard let lm = layoutManager, let tc = textContainer else { return super.intrinsicContentSize }
        lm.ensureLayout(for: tc)
        let h = lm.usedRect(for: tc).height
        return NSSize(width: NSView.noIntrinsicMetric, height: ceil(h) + 2)
    }

    override func layout() {
        super.layout()
        if abs(bounds.width - lastLaidOutWidth) > 0.5 {
            lastLaidOutWidth = bounds.width
            invalidateIntrinsicContentSize()
        }
    }

    override func didChangeText() {
        super.didChangeText()
        invalidateIntrinsicContentSize()
    }
}

struct SelectableText: NSViewRepresentable {
    let attributed: NSAttributedString
    let onSelect: (String, Int, Int) -> Void
    let onClear: () -> Void

    func makeNSView(context: Context) -> AutoTextView {
        let tv = AutoTextView()
        tv.isEditable = false
        tv.isSelectable = true
        tv.drawsBackground = false
        tv.textContainerInset = .zero
        tv.textContainer?.lineFragmentPadding = 0
        tv.textContainer?.widthTracksTextView = true
        tv.isHorizontallyResizable = false
        tv.isVerticallyResizable = true
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.font = NSFont.monospacedSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        tv.delegate = context.coordinator
        tv.textStorage?.setAttributedString(attributed)
        tv.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        return tv
    }

    func updateNSView(_ tv: AutoTextView, context: Context) {
        context.coordinator.parent = self
        if tv.string != attributed.string {
            tv.textStorage?.setAttributedString(attributed)
            tv.invalidateIntrinsicContentSize()
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: SelectableText
        init(_ parent: SelectableText) { self.parent = parent }

        func textViewDidChangeSelection(_ notification: Notification) {
            guard let tv = notification.object as? NSTextView else { return }
            let r = tv.selectedRange()
            if r.length == 0 {
                parent.onClear()
                return
            }
            let ns = tv.string as NSString
            guard r.location + r.length <= ns.length else { return }
            parent.onSelect(ns.substring(with: r), r.location, r.location + r.length)
        }
    }
}
