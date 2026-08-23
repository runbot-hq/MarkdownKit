// InlineRendererTests.swift
// RunBot
import Markdown
@testable import MarkdownKit
import Testing

@Suite struct InlineRendererTests {

    @Test func inlineParsingContract() throws {
        let blocks = Document(
            parsing: "plain **bold** *italic* `code` ~~strike~~ [link](https://example.com)"
        ).children.map { BlockParser.parse($0) }

        guard case .paragraph(let nodes) = try #require(blocks.first) else {
            Issue.record("Expected paragraph")
            return
        }

        #expect(nodes.contains {
            if case .text(let value) = $0 { return value.contains("plain") }
            return false
        })
        #expect(hasNode(in: nodes) { if case .strong(let inner) = $0 { return !inner.isEmpty }; return false })
        #expect(hasNode(in: nodes) { if case .emphasis(let inner) = $0 { return !inner.isEmpty }; return false })
        #expect(hasNode(in: nodes) { if case .code("code") = $0 { return true }; return false })
        #expect(hasNode(in: nodes) { if case .strikethrough = $0 { return true }; return false })
        #expect(hasNode(in: nodes) {
            if case .link(let destination, let children) = $0 {
                return destination == "https://example.com" && !children.isEmpty
            }
            return false
        })

        assertLinkDestinationSurvivesParsing()
        assertHardBreakEmitsNewline()
        assertUnknownContainerPreservesNestedVisibleText()
    }

    private func hasNode(
        in nodes: [InlineNode],
        _ predicate: (InlineNode) -> Bool
    ) -> Bool {
        nodes.contains(where: predicate)
    }

    /// Regression for #2731: destination and label text must survive InlineParser.
    private func assertLinkDestinationSurvivesParsing() {
        let nodes = inlines(from: "[RunBot](https://runbot.example.com/logs/123)")
        guard case .link(let destination, let children) = nodes.first else {
            Issue.record("expected .link node")
            return
        }
        #expect(destination == "https://runbot.example.com/logs/123")
        #expect(children.contains {
            if case .text(let text) = $0 { return text == "RunBot" }
            return false
        })
    }

    /// Regression for #2731: `.lineBreak` must be preserved, not collapsed.
    private func assertHardBreakEmitsNewline() {
        // Two trailing spaces produce a hard line break in CommonMark.
        let nodes = inlines(from: "line one  \nline two")
        #expect(hasNode(in: nodes) { if case .lineBreak = $0 { return true }; return false })
    }

    /// Regression for #2740: unsupported inline containers (e.g. Image) must
    /// preserve recursively nested visible text rather than discarding it.
    private func assertUnknownContainerPreservesNestedVisibleText() {
        let nodes = inlines(from: "![prefix **bold** and `code`](https://example.com/image.png)")
        guard case .unknown(let text) = nodes.first else {
            Issue.record("expected unknown inline fallback")
            return
        }
        #expect(text == "prefix bold and code")
    }

    private func inlines(from markdown: String) -> [InlineNode] {
        let blocks = Document(parsing: markdown).children.map { BlockParser.parse($0) }
        guard case .paragraph(let nodes) = blocks.first else { return [] }
        return nodes
    }
}
