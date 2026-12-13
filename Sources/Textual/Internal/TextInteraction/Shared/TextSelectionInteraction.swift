import SwiftUI

// MARK: - Overview
//
// `TextSelectionInteraction` manages the text selection model lifecycle for multiple `Text` fragments.
//
// Selection is opt-in through the `textSelection` environment value. When enabled, the modifier
// observes text layout changes via `overlayTextLayoutCollection` and creates or updates a
// `TextSelectionModel`. The model is then passed to the platform-specific implementation
// (`PlatformTextSelectionInteraction`), which presents the appropriate selection UI for macOS
// or iOS. This separation keeps model management in shared code while platform interactions
// remain independent.
//
// When the environment has a `textSelectionChange` handler, the modifier forwards the model's
// selection reports to it, moving the bounds from the view's own coordinates into the coordinate
// space the handler asked for.

struct TextSelectionInteraction: ViewModifier {
  #if TEXTUAL_ENABLE_TEXT_SELECTION
    @Environment(\.textSelection) private var textSelection
    @Environment(TextSelectionCoordinator.self) private var coordinator: TextSelectionCoordinator?

    @Environment(\.textSelectionChange) private var selectionChange

    @State private var model = TextSelectionModel()
    @State private var selectionReporter = SelectionReporter()
  #endif

  func body(content: Content) -> some View {
    #if TEXTUAL_ENABLE_TEXT_SELECTION
      if textSelection.allowsSelection {
        let _ = updateSelectionReporting()
        content
          // Handed over while the overlay draws, not from `onChange`: SwiftUI drops a change
          // action's later runs in the same frame, so a text that reparses or moves as it
          // appears kept an earlier, empty layout, and a click on a link there landed on nothing.
          .overlayTextLayoutCollection { layoutCollection in
            let _ = model.setCoordinator(coordinator)
            let _ = model.setLayoutCollection(layoutCollection)
            Color.clear
          }
          .modifier(PlatformTextSelectionInteraction(model: model))
          .onGeometryChange(for: CGPoint.self) {
            [coordinateSpace = selectionChange?.coordinateSpace] geometry in
            // Only track the origin when someone listens for selection changes
            coordinateSpace.map { geometry.frame(in: $0).origin } ?? .zero
          } action: { origin in
            selectionReporter.origin = origin
          }
      } else {
        content
      }
    #else
      content
    #endif
  }

  #if TEXTUAL_ENABLE_TEXT_SELECTION
    private func updateSelectionReporting() {
      // The reporter is a plain reference type, so updating it doesn't invalidate the view.
      // It always holds the latest handler, which may capture new state on every update.
      selectionReporter.handler = selectionChange
      model.onSelectionChange = selectionChange == nil ? nil : selectionReporter.report
    }
  #endif
}

#if TEXTUAL_ENABLE_TEXT_SELECTION
  private final class SelectionReporter {
    var handler: TextSelectionChangeHandler?
    /// The view's origin in the handler's coordinate space.
    var origin: CGPoint = .zero

    func report(_ selection: TextualSelection?) {
      handler?.action(
        selection.map {
          TextualSelection(text: $0.text, bounds: $0.bounds.offsetBy(dx: origin.x, dy: origin.y))
        }
      )
    }
  }
#endif

#if TEXTUAL_ENABLE_TEXT_SELECTION
  extension EnvironmentValues {
    @available(tvOS, unavailable)
    @available(watchOS, unavailable)
    @usableFromInline
    @Entry var textSelection: any TextSelectability.Type = DisabledTextSelectability.self
  }
#endif
