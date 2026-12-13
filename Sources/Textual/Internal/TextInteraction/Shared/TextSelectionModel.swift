#if TEXTUAL_ENABLE_TEXT_SELECTION
  import SwiftUI

  // MARK: - Overview
  //
  // `TextSelectionModel` is the shared state object that backs selection and interaction.
  //
  // Platform views (AppKit/UIKit) mutate `selectedRange` in response to gestures and editing
  // commands. The model delegates layout-specific work to a `TextLayoutCollection`, which can be
  // rebuilt at any time as SwiftUI resolves new `Text.Layout` values. When the layout collection
  // changes, the model attempts to reconcile the current selection into the new layout so the
  // selection stays stable across updates.
  //
  // The model also reports finished selection changes through `onSelectionChange`. Platform views
  // set `isTrackingSelection` while a gesture is in progress, so a drag reports once, when it ends.
  // Reconciling the selection into a new layout is not a change and is not reported.

  @MainActor @Observable
  final class TextSelectionModel {
    /// Incremented when `layoutCollection` changes while a selection remains active, so views
    /// redraw selection geometry even when the reconciled `IndexPath`s equal the previous ones.
    private(set) var layoutRevision = 0

    var selectedRange: TextRange? {
      willSet {
        selectionWillChange?()
      }
      didSet {
        if selectedRange != nil {
          coordinator?.modelDidSelectText(self)
        }
        selectionDidChange?()
        if !isTrackingSelection && !isReconcilingSelection {
          reportSelectionChange()
        }
      }
    }

    /// Called with the selection, or `nil`, when a selection change is complete.
    @ObservationIgnored
    var onSelectionChange: ((TextualSelection?) -> Void)?

    /// Whether a selection gesture is in progress. Changes are reported when it ends.
    @ObservationIgnored
    var isTrackingSelection = false {
      didSet {
        if oldValue && !isTrackingSelection {
          reportSelectionChange()
        }
      }
    }

    @ObservationIgnored
    private var reportedRange: TextRange?

    @ObservationIgnored
    private var isReconcilingSelection = false

    @ObservationIgnored
    var selectionWillChange: (() -> Void)?

    @ObservationIgnored
    var selectionDidChange: (() -> Void)?

    @ObservationIgnored
    private var layoutCollection: any TextLayoutCollection

    @ObservationIgnored
    private weak var coordinator: TextSelectionCoordinator?

    init(
      layoutCollection: any TextLayoutCollection = EmptyTextLayoutCollection(),
      coordinator: TextSelectionCoordinator? = nil
    ) {
      self.layoutCollection = layoutCollection
      setCoordinator(coordinator)
    }

    func setLayoutCollection(_ layoutCollection: any TextLayoutCollection) {
      guard !layoutCollection.isEqual(to: self.layoutCollection) else {
        return
      }

      let oldLayoutCollection = self.layoutCollection
      self.layoutCollection = layoutCollection

      guard let selectedRange else {
        return
      }

      defer {
        if self.selectedRange != nil {
          layoutRevision &+= 1
        }
      }

      guard layoutCollection.needsPositionReconciliation(with: oldLayoutCollection) else {
        return
      }

      // Try to reconcile the selected text range
      isReconcilingSelection = true
      self.selectedRange = layoutCollection.reconcileRange(
        selectedRange,
        from: oldLayoutCollection
      )
      isReconcilingSelection = false

      if self.selectedRange == nil {
        // The selected text is gone
        if !isTrackingSelection {
          reportSelectionChange()
        }
      } else if reportedRange == selectedRange {
        // Same selection in the new layout: keep it reported without reporting it again
        reportedRange = self.selectedRange
      }
    }

    func setCoordinator(_ coordinator: TextSelectionCoordinator?) {
      if self.coordinator === coordinator {
        return
      }

      self.coordinator = coordinator
      coordinator?.register(self)
    }

    func url(for point: CGPoint) -> URL? {
      layoutCollection.url(for: point)
    }

    func layoutIndex(of layout: Text.Layout) -> Int? {
      layoutCollection.index(of: layout)
    }

    private func reportSelectionChange() {
      guard let onSelectionChange else {
        return
      }

      let range = selectedRange.flatMap { $0.isCollapsed ? nil : $0 }
      guard range != reportedRange else {
        return
      }

      reportedRange = range
      onSelectionChange(range.map(selection(in:)))
    }
  }

  extension TextSelectionModel {
    var hasText: Bool {
      layoutCollection.stringLength > 0
    }

    var startPosition: TextPosition {
      layoutCollection.startPosition
    }

    var endPosition: TextPosition {
      layoutCollection.endPosition
    }

    func contains(_ position: TextPosition) -> Bool {
      layoutCollection.contains(position)
    }

    func attributedText(in range: TextRange) -> NSAttributedString {
      layoutCollection.attributedText(in: range)
    }

    func text(in range: TextRange) -> String {
      attributedText(in: range).string
    }

    /// The selection in `range`, with its bounds in the layout collection's coordinates.
    func selection(in range: TextRange) -> TextualSelection {
      let bounds = selectionRects(for: range)
        .map(\.rect)
        .reduce(CGRect.null) { $0.union($1) }

      return TextualSelection(
        text: Formatter(attributedText(in: range)).plainText(),
        bounds: bounds.isNull ? .zero : bounds
      )
    }

    func position(from position: TextPosition, offset: Int) -> TextPosition? {
      layoutCollection.position(from: position, offset: offset)
    }

    func offset(from: TextPosition, to: TextPosition) -> Int {
      layoutCollection.characterIndex(at: to) - layoutCollection.characterIndex(at: from)
    }

    func firstRect(for range: TextRange) -> CGRect {
      layoutCollection.firstRect(for: range)
    }

    func caretRect(for position: TextPosition) -> CGRect {
      layoutCollection.caretRect(for: position)
    }

    func selectionRects(for range: TextRange) -> [TextSelectionRect] {
      layoutCollection.selectionRects(for: range)
    }

    func selectionRects(for range: TextRange, layout: Text.Layout) -> [TextSelectionRect] {
      layoutCollection.selectionRects(for: range, layout: layout)
    }

    func closestPosition(to point: CGPoint) -> TextPosition? {
      layoutCollection.closestPosition(to: point)
    }

    func closestPosition(to point: CGPoint, within range: TextRange) -> TextPosition? {
      guard let position = closestPosition(to: point) else { return nil }
      if position <= range.start { return range.start }
      if position >= range.end { return range.end }
      return position
    }

    func isPositionAtBlockBoundary(_ position: TextPosition) -> Bool {
      layoutCollection.isPositionAtBlockBoundary(position)
    }

    func positionAbove(_ position: TextPosition, anchor: TextPosition) -> TextPosition? {
      layoutCollection.positionAbove(position, anchor: anchor)
    }

    func positionBelow(_ position: TextPosition, anchor: TextPosition) -> TextPosition? {
      layoutCollection.positionBelow(position, anchor: anchor)
    }

    func characterRange(at point: CGPoint) -> TextRange? {
      layoutCollection.characterRange(at: point)
    }

    func blockStart(for position: TextPosition) -> TextPosition? {
      layoutCollection.blockStart(for: position)
    }

    func blockEnd(for position: TextPosition) -> TextPosition? {
      layoutCollection.blockEnd(for: position)
    }

    func blockRange(for position: TextPosition) -> TextRange? {
      layoutCollection.blockRange(for: position)
    }

    @available(macOS 10.0, *)
    @available(iOS, unavailable)
    @available(visionOS, unavailable)
    func wordRange(for position: TextPosition) -> TextRange? {
      layoutCollection.wordRange(for: position)
    }

    @available(macOS 10.0, *)
    @available(iOS, unavailable)
    @available(visionOS, unavailable)
    func nextWord(from position: TextPosition) -> TextPosition? {
      layoutCollection.nextWord(from: position)
    }

    @available(macOS 10.0, *)
    @available(iOS, unavailable)
    @available(visionOS, unavailable)
    func previousWord(from position: TextPosition) -> TextPosition? {
      layoutCollection.previousWord(from: position)
    }
  }
#endif
