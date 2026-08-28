// MarkdownFixtureTests.swift
// MarkdownKit
//
// End-to-end fixture contract: feed a representative document through
// BlockParser once and assert the normalized block structure.
import Testing
import Markdown
@testable import MarkdownKit

@Suite struct MarkdownFixtureTests {

    // Representative fixture covering every supported block type + edge cases.
    private static let fixture = """
    # Heading 1

    A paragraph with **bold**, *italic*, ~~strike~~, `code`, and a [link](https://example.com).

    ## Heading 2

    > A block quote with nested **formatting**.

    ### Ordered list

    1. First item
    2. Second item
       - Nested bullet
    3. Third item

    ### Unordered list

    - Alpha
    - Beta
    - Gamma

    ---

    ```swift
    let greeting = "Hello, MarkdownKit!"
    print(greeting)
    ```

    ```
    plain block, no language
    ```

    | Left | Center | Right |
    |:-----|:------:|------:|
    | 1    |   2    |     3 |
    | long cell content here | short | x |

    Trailing paragraph after table.
    """

    @Test func representativeDocumentContract() throws {
        let blocks = Document(parsing: Self.fixture).children.map { BlockParser.parse($0) }
        try #require(!blocks.isEmpty)

        try assertSupportedBlockCoverage(in: blocks)
        assertNoUnknownBlocks(in: blocks)
        try assertNestedOrderedContent(in: blocks)
        try assertTableShape(in: blocks)

        guard case .paragraph = try #require(blocks.last) else {
            Issue.record("expected trailing paragraph")
            return
        }
    }

    private func assertSupportedBlockCoverage(in blocks: [MarkdownBlock]) throws {
        let expected: [(String, (MarkdownBlock) -> Bool)] = [
            ("heading", { if case .heading = $0 { return true }; return false }),
            ("paragraph", { if case .paragraph = $0 { return true }; return false }),
            ("orderedList", { if case .orderedList = $0 { return true }; return false }),
            ("unorderedList", { if case .unorderedList = $0 { return true }; return false }),
            ("blockQuote", { if case .blockQuote = $0 { return true }; return false }),
            ("thematicBreak", { if case .thematicBreak = $0 { return true }; return false }),
            ("codeBlock", { if case .codeBlock = $0 { return true }; return false }),
            ("table", { if case .table = $0 { return true }; return false })
        ]
        for (label, matches) in expected {
            #expect(blocks.contains(where: matches), "fixture is missing a \(label) block")
        }
    }

    private func assertNoUnknownBlocks(in blocks: [MarkdownBlock]) {
        let unknownBlocks = blocks.filter {
            if case .unknown = $0 { return true }
            return false
        }
        #expect(unknownBlocks.isEmpty, "Fixture produced unexpected .unknown blocks: \(unknownBlocks)")
    }

    private func assertNestedOrderedContent(in blocks: [MarkdownBlock]) throws {
        let hasNestedBullet: (MarkdownBlock) -> Bool = {
            if case .unorderedList = $0 { return true }
            return false
        }
        for block in blocks {
            guard case .orderedList(let items, _) = block else { continue }
            for item in items where item.contains(where: hasNestedBullet) {
                #expect(!item.isEmpty)
                return
            }
        }
        Issue.record("expected nested unordered content inside the ordered list")
    }

    private func assertTableShape(in blocks: [MarkdownBlock]) throws {
        guard case .table(let model) = blocks.first(where: {
            if case .table = $0 { return true }
            return false
        }) else {
            Issue.record("expected table block")
            return
        }
        #expect(model.columnCount == 3)
        #expect(model.rows.count == 2)
    }
}
