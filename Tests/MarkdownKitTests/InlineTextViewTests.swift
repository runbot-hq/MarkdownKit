// InlineTextViewTests.swift
// MarkdownKit
//
// Pins two rendering behaviours that had no coverage: the link-scheme
// allowlist required by DESIGN.md ("Treat input as untrusted"), and the
// presentation-intent union that keeps nested emphasis intact.
import Testing
import SwiftUI
@testable import MarkdownKit

@Suite("InlineTextView")
@MainActor
struct InlineTextViewTests {

    private func attributed(_ nodes: [InlineNode]) -> AttributedString {
        InlineTextView(inlines: nodes, style: MarkdownStyle())
            .attributedString(for: nodes)
    }

    private struct LinkCase {
        let destination: String
        let isActionable: Bool
    }

    /// Only http and https destinations may become actionable links. Every other
    /// scheme must render as inert text so untrusted Markdown cannot dispatch a
    /// system action on click.
    @Test func onlyHTTPAndHTTPSLinksAreActionable() {
        let cases = [
            LinkCase(destination: "https://example.com", isActionable: true),
            LinkCase(destination: "http://example.com", isActionable: true),
            LinkCase(destination: "HTTPS://EXAMPLE.COM", isActionable: true),
            LinkCase(destination: "javascript:alert(1)", isActionable: false),
            LinkCase(destination: "file:///etc/passwd", isActionable: false),
            LinkCase(destination: "data:text/html,<script>x</script>", isActionable: false),
            LinkCase(destination: "runbot://open/step/1", isActionable: false),
            LinkCase(destination: "mailto:someone@example.com", isActionable: false),
            LinkCase(destination: "", isActionable: false)
        ]

        for testCase in cases {
            let result = attributed([
                .link(destination: testCase.destination, inlines: [.text("click")])
            ])
            let hasLink = result.runs.contains { $0.link != nil }
            #expect(
                hasLink == testCase.isActionable,
                "destination \(testCase.destination.debugDescription) should \(testCase.isActionable ? "" : "not ")be actionable"
            )
            // The label text stays visible either way — inert, never dropped.
            #expect(String(result.characters) == "click")
        }
    }

    /// `***bold italic***` must carry both intents on the same run; the renderer
    /// unions intents into existing runs rather than overwriting them.
    @Test func nestedEmphasisUnionsPresentationIntents() {
        let result = attributed([.strong([.emphasis([.text("both")])])])

        #expect(String(result.characters) == "both")
        for run in result.runs {
            let intent = run.inlinePresentationIntent ?? []
            #expect(intent.contains(.stronglyEmphasized))
            #expect(intent.contains(.emphasized))
        }
    }
}
