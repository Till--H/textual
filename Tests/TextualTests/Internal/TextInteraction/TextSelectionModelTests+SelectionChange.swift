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
    func reconciledSelectionIsNotReportedAgain() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      model.selectedRange = try firstWord(in: model)
      let relayout = try ReconcilingTextLayoutCollection(fixtureName: "two-paragraphs-bidi")

      // when
      model.setLayoutCollection(relayout)

      // then
      #expect(model.selectedRange != nil)
      #expect(reports.values.count == 1)
    }

    @Test
    func selectionLostInRelayoutIsReported() throws {
      // given
      let model = try TextSelectionModel(fixtureName: "two-paragraphs-bidi")
      let reports = Reports(model)
      model.selectedRange = try firstWord(in: model)
      let relayout = try ReconcilingTextLayoutCollection(fixtureName: "empty")

      // when
      model.setLayoutCollection(relayout)

      // then
      #expect(model.selectedRange == nil)
      #expect(reports.values.count == 2)
      #expect(reports.values.last == .some(nil))
    }

    @Test
    func reconcilesSynchronouslyWhenRunsSplit() throws {
      // Reproduces highlighting a selected substring (e.g. adding a comment on a selection):
      // a 20-slice single run splits into 3 runs whose first run has only 3 slices, while the
      // selection started at slice 13. Querying `selectionRects` immediately after
      // `setLayoutCollection` must use the reconciled range rather than trapping on `slices[13]`.
      let text = "0123456789abcdefghij"
      let initial = makeLineCollection(text: text, runLengths: [20])
      let split = makeLineCollection(text: text, runLengths: [3, 10, 7])
      let model = TextSelectionModel(layoutCollection: initial)
      let start = try #require(model.position(from: model.startPosition, offset: 13))
      let end = try #require(model.position(from: model.startPosition, offset: 18))
      model.selectedRange = TextRange(start: start, end: end)

      model.setLayoutCollection(split)

      let reconciled = try #require(model.selectedRange)
      #expect(model.text(in: reconciled) == "defgh")
      #expect(!model.selectionRects(for: reconciled).isEmpty)
    }

    @Test
    func bumpsLayoutRevisionWhenReconciledRangeHasSameIndexPaths() throws {
      let text = "0123456789abcdefghij"
      let initial = makeLineCollection(text: text, runLengths: [20])
      let split = makeLineCollection(text: text, runLengths: [3, 17])
      let model = TextSelectionModel(layoutCollection: initial)
      let start = model.startPosition
      let end = try #require(model.position(from: start, offset: 3))
      let initialRange = TextRange(start: start, end: end)
      model.selectedRange = initialRange
      let revisionBefore = model.layoutRevision

      model.setLayoutCollection(split)

      #expect(model.selectedRange == initialRange)
      #expect(model.layoutRevision != revisionBefore)
    }

    @Test
    func clearsOutOfBoundsSelectionWhenReconciling() {
      let initial = makeLineCollection(text: "hello", runLengths: [5])
      let updated = makeLineCollection(text: "hello", runLengths: [2, 3])
      let model = TextSelectionModel(layoutCollection: initial)
      let stale = TextPosition(
        indexPath: IndexPath(runSlice: 99, run: 0, line: 0, layout: 0),
        affinity: .downstream
      )
      model.selectedRange = TextRange(start: model.startPosition, end: stale)

      model.setLayoutCollection(updated)

      #expect(model.selectedRange == nil)
    }

    @Test
    func layoutHandoffAppliesLatestCollectionAfterUpdate() async throws {
      let handoff = LayoutHandoff()
      let coordinator = TextSelectionCoordinator()
      let model = TextSelectionModel()
      let empty = try TextSelectionModel(fixtureName: "empty")
      let populated = try ReconcilingTextLayoutCollection(fixtureName: "two-paragraphs-bidi")
      _ = empty

      handoff.send(EmptyTextLayoutCollection(), to: model, coordinator: nil)
      handoff.send(populated, to: model, coordinator: coordinator)
      #expect(!model.hasText)

      await Task.yield()

      #expect(model.hasText)
    }

    private func makeLineCollection(
      text: String,
      runLengths: [Int]
    ) -> ReconcilingInlineLayoutCollection {
      var cursor = 0
      var runs: [CodableTextRun] = []
      for length in runLengths {
        var slices: [CodableTextRunSlice] = []
        for i in 0..<length {
          let index = cursor + i
          slices.append(
            CodableTextRunSlice(
              typographicBounds: CGRect(x: CGFloat(index * 8), y: 0, width: 8, height: 16),
              characterRange: index..<(index + 1)
            )
          )
        }
        runs.append(
          CodableTextRun(
            isRightToLeft: false,
            typographicBounds: CGRect(
              x: CGFloat(cursor * 8), y: 0, width: CGFloat(length * 8), height: 16
            ),
            url: nil,
            _slices: slices
          )
        )
        cursor += length
      }
      let bounds = CGRect(x: 0, y: 0, width: CGFloat(cursor * 8), height: 16)
      let line = CodableTextLine(origin: .zero, typographicBounds: bounds, _runs: runs)
      let layout = CodableTextLayout(
        attributedString: NSAttributedString(string: text),
        origin: .zero,
        bounds: bounds,
        _lines: [line]
      )
      return ReconcilingInlineLayoutCollection(layouts: [layout])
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

  private struct ReconcilingInlineLayoutCollection: TextLayoutCollection {
    let layouts: [any Textual.TextLayout]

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
