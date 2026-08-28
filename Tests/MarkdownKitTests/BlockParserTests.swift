// BlockParserTests.swift
// MarkdownKit
import Testing
import Markdown
@testable import MarkdownKit

@Suite struct BlockParserTests {

    private static let markdown = """
    # H1
    ## H2
    ### H3

    Paragraph text.

    ---

    ```swift
    let x = 1
    ```

    ```
    plain code
    ```

    - A
    - B

    1. First
    2. Second

    > Quote

    | A | B |
    |---|---|
    | 1 | 2 |
    """

    /// Lazily-built once per suite run; parsing twice would be wasteful.
    private static let blocks: [MarkdownBlock] =
        Document(parsing: markdown).children.map { BlockParser.parse($0) }

    private func requireBlock(
        _ blocks: [MarkdownBlock],
        at index: Int
    ) throws -> MarkdownBlock {
        try #require(blocks.indices.contains(index))
        return blocks[index]
    }

    @Test func blockDispatchContract() throws {
        let blocks = Self.blocks
        try assertHeadings(in: blocks)
        try assertParagraphAndThematicBreak(in: blocks)
        try assertCodeBlocks(in: blocks)
        try assertLists(in: blocks)
        try assertQuoteAndTable(in: blocks)
        try assertUnknownBlockPreservesText()
    }

    private func assertHeadings(in blocks: [MarkdownBlock]) throws {
        for (index, expectedLevel) in [1, 2, 3].enumerated() {
            guard case .heading(let level, _) = try requireBlock(blocks, at: index) else {
                Issue.record("block \(index): expected heading")
                return
            }
            #expect(level == expectedLevel)
        }
    }

    private func assertParagraphAndThematicBreak(in blocks: [MarkdownBlock]) throws {
        guard case .paragraph(let inlines) = try requireBlock(blocks, at: 3) else {
            Issue.record("block 3: expected paragraph")
            return
        }
        #expect(!inlines.isEmpty)

        guard case .thematicBreak = try requireBlock(blocks, at: 4) else {
            Issue.record("block 4: expected thematicBreak")
            return
        }
    }

    private func assertCodeBlocks(in blocks: [MarkdownBlock]) throws {
        guard case .codeBlock(let taggedCode, let language) = try requireBlock(blocks, at: 5) else {
            Issue.record("block 5: expected codeBlock")
            return
        }
        #expect(language == "swift")
        #expect(taggedCode.contains("let x = 1"))

        guard case .codeBlock(_, let untaggedLanguage) = try requireBlock(blocks, at: 6) else {
            Issue.record("block 6: expected codeBlock")
            return
        }
        #expect(untaggedLanguage == nil)
    }

    private func assertLists(in blocks: [MarkdownBlock]) throws {
        guard case .unorderedList(let bullets) = try requireBlock(blocks, at: 7) else {
            Issue.record("block 7: expected unorderedList")
            return
        }
        #expect(bullets.count == 2)

        guard case .orderedList(let items, let start) = try requireBlock(blocks, at: 8) else {
            Issue.record("block 8: expected orderedList")
            return
        }
        #expect(items.count == 2)
        #expect(start == 1)

        // A list beginning at "7." must preserve its start index rather than
        // renumbering from 1.
        let offsetBlocks = Document(parsing: "7. seventh\n8. eighth\n9. ninth")
            .children.map { BlockParser.parse($0) }
        guard case .orderedList(let offsetItems, let offsetStart) = try requireBlock(offsetBlocks, at: 0) else {
            Issue.record("expected orderedList")
            return
        }
        #expect(offsetItems.count == 3)
        #expect(offsetStart == 7)
    }

    private func assertQuoteAndTable(in blocks: [MarkdownBlock]) throws {
        guard case .blockQuote(let inner) = try requireBlock(blocks, at: 9) else {
            Issue.record("block 9: expected blockQuote")
            return
        }
        #expect(!inner.isEmpty)

        guard case .table = try requireBlock(blocks, at: 10) else {
            Issue.record("block 10: expected table")
            return
        }
    }

    /// Raw HTML must retain visible fallback text instead of becoming `.unknown("")`
    /// and disappearing from the view.
    private func assertUnknownBlockPreservesText() throws {
        let blocks = Document(parsing: "<div>some html</div>").children.map { BlockParser.parse($0) }

        switch try #require(blocks.first) {
        case .unknown(let plainText):
            #expect(!plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            #expect(plainText.contains("some html"))
        case .paragraph(let inlines):
            #expect(!inlines.isEmpty)
        default:
            Issue.record("Expected readable fallback for raw HTML")
        }
    }
}
