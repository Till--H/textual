#if TEXTUAL_ENABLE_TEXT_SELECTION && !targetEnvironment(macCatalyst)
  import Foundation
  import SwiftUI
  import Testing

  @testable import Textual

  @MainActor
  struct TextSelectionChangeTests {
    @Test
    func reportsSelection() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      let range = try firstWord(in: model)
      let expectedBounds = model.selectionRects(for: range)
        .map(\.rect)
        .reduce(CGRect.null) { $0.union($1) }

      // when
      model.selectedRange = range

      // then
      #expect(reports.values == [TextualSelection(text: "This", bounds: expectedBounds)])
    }

    @Test
    func reportsNilWhenCleared() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      model.selectedRange = try firstWord(in: model)

      // when
      model.selectedRange = nil

      // then
      #expect(reports.values.count == 2)
      #expect(reports.values.last == .some(nil))
    }

    @Test
    func collapsedRangeCountsAsNoSelection() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)

      // when
      model.selectedRange = TextRange(start: model.startPosition, end: model.startPosition)

      // then
      #expect(reports.values.isEmpty)
    }

    @Test
    func reportsSameSelectionOnce() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      let range = try firstWord(in: model)

      // when
      model.selectedRange = range
      model.selectedRange = range

      // then
      #expect(reports.values.count == 1)
    }

    @Test
    func reportsOnceWhenTrackingEnds() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      let start = model.startPosition
      let end = try #require(model.position(from: start, offset: 7))

      // when
      model.isTrackingSelection = true
      model.selectedRange = try firstWord(in: model)
      model.selectedRange = TextRange(start: start, end: end)

      // then
      #expect(reports.values.isEmpty)

      // when
      model.isTrackingSelection = false

      // then
      #expect(reports.values.map { $0?.text } == ["This is"])
    }

    @Test
    func trackingWithoutChangeReportsNothing() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)

      // when
      model.isTrackingSelection = true
      model.selectedRange = nil
      model.isTrackingSelection = false

      // then
      #expect(reports.values.isEmpty)
    }

    @Test
    func clearingByCoordinatorIsReported() throws {
      // given
      let coordinator = TextSelectionCoordinator()
      let first = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let second = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      first.setCoordinator(coordinator)
      second.setCoordinator(coordinator)
      let firstReports = Reports(first)
      let secondReports = Reports(second)
      first.selectedRange = try firstWord(in: first)

      // when
      second.selectedRange = try firstWord(in: second)

      // then
      #expect(firstReports.values.count == 2)
      #expect(firstReports.values.last == .some(nil))
      #expect(secondReports.values.map { $0?.text } == ["This"])
    }

    @Test
    func reconciledSelectionIsNotReportedAgain() async throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      model.selectedRange = try firstWord(in: model)
      let relayout = try ReconcilingTextLayoutCollection(fixtureName: "two-paragraphs-bidi")

      // when
      model.setLayoutCollection(relayout)
      await Task.yield()  // the reconciled selection is set after the update

      // then
      #expect(model.selectedRange != nil)
      #expect(reports.values.count == 1)
    }

    @Test
    func selectionLostInRelayoutIsReported() async throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      model.selectedRange = try firstWord(in: model)
      let relayout = try ReconcilingTextLayoutCollection(fixtureName: "empty")

      // when
      model.setLayoutCollection(relayout)
      await Task.yield()  // the reconciled selection is set after the update

      // then
      #expect(model.selectedRange == nil)
      #expect(reports.values.count == 2)
      #expect(reports.values.last == .some(nil))
    }

    private func firstWord(in model: TextSelectionModel) throws -> Textual.TextRange {
      let start = model.startPosition
      let end = try #require(model.position(from: start, offset: 4))
      return TextRange(start: start, end: end)
    }
  }

  @MainActor
  private final class Reports {
    var values: [TextualSelection?] = []

    init(_ model: TextSelectionModel) {
      model.onSelectionChange = { [weak self] in
        self?.values.append($0)
      }
    }
  }

  /// A layout collection that always asks the model to reconcile its selection, like a new
  /// layout after the text changed.
  private struct ReconcilingTextLayoutCollection: TextLayoutCollection {
    let base: CodableTextLayoutCollection

    var layouts: [any Textual.TextLayout] {
      base.layouts
    }

    init(fixtureName name: String) throws {
      let url = try #require(
        Bundle.module.url(
          forResource: "Fixtures/TextSelectionModel/\(name)",
          withExtension: "json"
        )
      )
      base = try JSONDecoder().decode(
        CodableTextLayoutCollection.self,
        from: Data(contentsOf: url)
      )
    }

    func isEqual(to other: any Textual.TextLayoutCollection) -> Bool {
      false
    }

    func needsPositionReconciliation(with other: any Textual.TextLayoutCollection) -> Bool {
      true
    }

    func index(of layout: Text.Layout) -> Int? {
      nil
    }
  }
#endif
