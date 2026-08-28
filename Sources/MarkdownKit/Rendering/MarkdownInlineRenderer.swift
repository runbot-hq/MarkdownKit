// MarkdownInlineRenderer.swift
// MarkdownKit
import Markdown
import SwiftUI

// MARK: - InlineParser

/// Converts `swift-markdown` inline AST nodes into `[InlineNode]`.
///
/// Inline nodes are normalised eagerly during block parsing, so this runs off the
/// main actor along with the rest of `BlockParser`.
public enum InlineParser {

    /// Parses the direct children of any `Markup` node as inline nodes.
    public static func parse(_ markup: any Markup) -> [InlineNode] {
        markup.children.compactMap { node(from: $0) }
    }

    /// Extracts all visible text recursively from a normalized inline node.
    private static func plainText(from node: InlineNode) -> String {
        switch node {
        case .text(let string), .code(let string), .unknown(let string):
            return string
        case .softBreak:
            return " "
        case .lineBreak:
            return "\n"
        case .strong(let children), .emphasis(let children), .strikethrough(let children):
            return children.map { plainText(from: $0) }.joined()
        case .link(_, let children):
            return children.map { plainText(from: $0) }.joined()
        }
    }

    /// Converts one inline `Markup` node, returning `nil` for nodes that carry no
    /// visible text at all — those are dropped rather than rendered as an empty run.
    static func node(from markup: any Markup) -> InlineNode? {
        switch markup {
        case let t as Markdown.Text:
            return .text(t.string)
        case is SoftBreak:
            return .softBreak
        case is LineBreak:
            return .lineBreak
        case let c as InlineCode:
            return .code(c.code)
        case let s as Strong:
            return .strong(parse(s))
        case let e as Emphasis:
            return .emphasis(parse(e))
        case let st as Strikethrough:
            return .strikethrough(parse(st))
        case let l as Markdown.Link:
            return .link(destination: l.destination ?? "", inlines: parse(l))
        // Unsupported inline HTML is preserved as literal readable text.
        // Interpreting or rendering HTML is deliberately out of scope: the renderer
        // is native SwiftUI, and executing markup from untrusted input is not a
        // capability this package wants.
        case let html as InlineHTML:
            return .unknown(html.rawHTML)
        default:
            // Unknown inline container: preserve children without inventing emphasis styling.
            // Leaf nodes with no children (e.g. Image alt-text holder) return nil silently.
            let children = parse(markup)
            guard !children.isEmpty else { return nil }
            let text = children.map { Self.plainText(from: $0) }.joined()
            guard !text.isEmpty else { return nil }
            return .unknown(text)
        }
    }
}

// MARK: - InlineTextView

/// Renders a `[InlineNode]` array as a single SwiftUI `Text`.
///
/// Builds an `AttributedString` incrementally so that per-run formatting (bold,
/// italic, strikethrough, colour, font) is fully expressed. Concatenating `Text`
/// values cannot express a run that carries two intents at once — see
/// `addingIntent(_:to:)` — so the attributed path is required on every supported
/// OS version, not merely preferred on newer ones.
@MainActor
public struct InlineTextView: View {
    /// The inline nodes to render as a single attributed `Text`.
    public let inlines: [InlineNode]
    /// Style tokens controlling fonts and colours.
    public let style: MarkdownStyle

    /// Creates an inline text view for the given inline nodes and style.
    public init(inlines: [InlineNode], style: MarkdownStyle) {
        self.inlines = inlines
        self.style = style
    }

    public var body: some View {
        SwiftUI.Text(attributedString(for: inlines))
    }

    // MARK: Private

    /// Recursively builds an `AttributedString` for the given inline nodes.
    ///
    /// Internal rather than private so tests can assert the link-scheme allowlist
    /// and nested-emphasis intent union directly, without a view host.
    func attributedString(for nodes: [InlineNode]) -> AttributedString {
        nodes.reduce(into: AttributedString()) { result, node in
            result += attributed(node)
        }
    }

    /// Unions `intent` into every run of the rendered children rather than
    /// overwriting, so nested emphasis (e.g. `***bold italic***`) keeps both
    /// `.stronglyEmphasized` and `.emphasized` on the same run.
    private func addingIntent(
        _ intent: InlinePresentationIntent,
        to children: [InlineNode]
    ) -> AttributedString {
        var result = attributedString(for: children)
        let runs = result.runs.map { ($0.range, $0.inlinePresentationIntent ?? []) }
        for (range, existing) in runs {
            result[range].inlinePresentationIntent = existing.union(intent)
        }
        return result
    }

    /// Converts a single `InlineNode` into an `AttributedString` run.
    private func attributed(_ node: InlineNode) -> AttributedString {
        switch node {
        case .text(let s):
            return AttributedString(s)

        case .softBreak:
            return AttributedString(" ")

        case .lineBreak:
            return AttributedString("\n")

        case .code(let s):
            var a = AttributedString(s)
            a.swiftUI.font = style.monoFont
            a.swiftUI.foregroundColor = style.textSecondary
            a.swiftUI.backgroundColor = style.inlineCodeBackground
            return a

        case .strong(let children):
            return addingIntent(.stronglyEmphasized, to: children)

        case .emphasis(let children):
            return addingIntent(.emphasized, to: children)

        case .strikethrough(let children):
            var a = attributedString(for: children)
            a.strikethroughStyle = .single
            return a

        case .link(let destination, let children):
            var a = attributedString(for: children)
            // Only make http/https links actionable. Markdown here comes from
            // untrusted CI log output; permitting file://, runbot://, or other
            // registered schemes would let log content dispatch arbitrary
            // system actions on click.
            if let url = URL(string: destination),
               let scheme = url.scheme?.lowercased(),
               scheme == "http" || scheme == "https" {
                a.link = url
            }
            // Deliberately outside the guard: a rejected link keeps link styling but
            // does nothing on click. Colouring it consistently keeps the author's
            // emphasis visible; the trade-off is that an inert link is not visually
            // distinguishable from a working one.
            a.swiftUI.foregroundColor = style.accent
            if !style.showsLinkUnderline {
                // AttributedString underlines a `.link` run automatically and offers no
                // way to switch that off, so the underline is drawn in clear rather
                // than removed. This is a workaround, not a style choice.
                a.swiftUI.underlineStyle = Text.LineStyle(pattern: .solid, color: .clear)
            }
            return a

        case .unknown(let s):
            return AttributedString(s)
        }
    }
}
