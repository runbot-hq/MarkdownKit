// MarkdownCodeBlockView.swift
// MarkdownKit
import SwiftUI

/// Renders a fenced code block with Highlightr syntax highlighting.
///
/// Falls back to unhighlighted text when the highlighter returns `nil`. That means
/// a JavaScriptCore failure — *not* an unrecognised language, which highlight.js
/// resolves by auto-detecting instead of failing. The language label is shown above
/// the block whenever the fence carried one.
@MainActor
public struct MarkdownCodeBlockView: View {
    /// The raw code string to highlight and display.
    public let code: String
    /// The language tag exactly as written on the fence, or `nil` when untagged.
    ///
    /// Passed to highlight.js without normalisation. highlight.js matches language
    /// names case-insensitively, so `SWIFT`, `Swift` and `swift` all highlight the
    /// same way.
    public let language: String?
    /// Style tokens controlling typography, colours, and geometry.
    public let style: MarkdownStyle

    @Environment(\.colorScheme) private var colorScheme

    /// Creates a code block view for the given code, optional language, and style.
    public init(code: String, language: String?, style: MarkdownStyle) {
        self.code = code
        self.language = language
        self.style = style
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let lang = language, !lang.isEmpty {
                Text(lang.uppercased())
                    .font(style.labelFont)
                    .foregroundColor(style.textTertiary)
                    .padding(.horizontal, style.spacingSM)
                    .padding(.top, style.spacingXS)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                Group {
                    // "plaintext" is load-bearing rather than cosmetic: an empty or
                    // unrecognised language makes highlight.js auto-detect, which will
                    // guess a syntax for untagged output. Naming plaintext suppresses
                    // that.
                    //
                    // Keep this expression identical to the one in HighlightPrewarmer.
                    // MarkdownHighlighter's cache key holds the raw language string, so
                    // any divergence makes every prewarmed entry miss and silently turns
                    // prewarming into wasted work.
                    let effectiveLang = language.flatMap { $0.isEmpty ? nil : $0 } ?? "plaintext"
                    if let attributed = MarkdownHighlighter.shared.highlight(
                        code,
                        language: effectiveLang,
                        colorScheme: colorScheme
                    ) {
                        Text(attributed)
                    } else {
                        Text(code)
                            .font(style.monoFont)
                            .foregroundColor(style.textSecondary)
                    }
                }
                .font(style.monoFont)
                .lineSpacing(style.codeBlockLineSpacing)
                .fixedSize(horizontal: true, vertical: false)
                .padding(style.spacingSM)
            }
            .frame(maxWidth: .infinity)
        }
        .background(style.surfaceElevated)
        .cornerRadius(style.radiusSmall)
        .overlay(
            RoundedRectangle(cornerRadius: style.radiusSmall)
                .strokeBorder(style.borderSubtle, lineWidth: 0.5)
        )
        .padding(.bottom, style.blockBottomSpacing)
    }
}
