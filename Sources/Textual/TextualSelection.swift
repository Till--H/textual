import SwiftUI

/// A non-empty text selection in an ``InlineText`` or ``StructuredText``.
///
/// Use ``TextualNamespace/onSelectionChange(coordinateSpace:perform:)`` to receive the selection
/// when the user finishes selecting text, for example to show your own actions next to it.
public struct TextualSelection: Hashable, Sendable {
  /// The selected text as plain text.
  public var text: String

  /// The bounding rectangle of the selected text, in the coordinate space passed to
  /// ``TextualNamespace/onSelectionChange(coordinateSpace:perform:)``.
  public var bounds: CGRect

  /// Creates a selection with the given text and bounds.
  public init(text: String, bounds: CGRect) {
    self.text = text
    self.bounds = bounds
  }
}

extension TextualNamespace where Base: View {
  /// Adds an action to perform when the user finishes changing the text selection.
  ///
  /// Textual calls `action` once per change, after the change is complete: when the mouse button
  /// is released, after a keyboard selection change, or after Select All. It doesn't call
  /// `action` while the user is still dragging. When the selection is cleared, `action`
  /// receives `nil`.
  ///
  /// ```swift
  /// StructuredText(markdown: content)
  ///   .textual.textSelection(.enabled)
  ///   .textual.onSelectionChange(coordinateSpace: .named("chat")) { selection in
  ///     self.selection = selection
  ///   }
  /// ```
  ///
  /// Scrollable regions such as code blocks have their own selection. When the user selects text
  /// in one of them, the action receives `nil` for the selection it clears and then the new
  /// selection.
  ///
  /// - Parameters:
  ///   - coordinateSpace: The coordinate space for ``TextualSelection/bounds``.
  ///   - action: The action to perform, with the new selection or `nil`.
  @available(tvOS, unavailable)
  @available(watchOS, unavailable)
  public func onSelectionChange(
    coordinateSpace: some CoordinateSpaceProtocol = .global,
    perform action: @escaping (TextualSelection?) -> Void
  ) -> some View {
    #if TEXTUAL_ENABLE_TEXT_SELECTION
      base.environment(
        \.textSelectionChange,
        TextSelectionChangeHandler(
          coordinateSpace: coordinateSpace.coordinateSpace,
          action: action
        )
      )
    #else
      base
    #endif
  }
}

#if TEXTUAL_ENABLE_TEXT_SELECTION
  struct TextSelectionChangeHandler {
    let coordinateSpace: CoordinateSpace
    let action: (TextualSelection?) -> Void
  }

  private struct TextSelectionChangeKey: EnvironmentKey {
    static var defaultValue: TextSelectionChangeHandler? { nil }
  }

  extension EnvironmentValues {
    var textSelectionChange: TextSelectionChangeHandler? {
      get { self[TextSelectionChangeKey.self] }
      set { self[TextSelectionChangeKey.self] = newValue }
    }
  }
#endif
