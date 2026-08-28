// MarkdownDetector.swift
// MarkdownKit
import Foundation
import Markdown

/// Scores a log string for markdown content and decides whether to auto-render it.
///
/// Imports no SwiftUI, so the whole heuristic is testable headlessly.
///
/// - Important: Always pass **ANSI-stripped** text. Raw escape sequences both
///   degrade AST scoring and would render as literal characters in
///   `MarkdownDocumentView`. This type does not strip them, so a caller reading
///   terminal or CI output must strip ANSI first.
public enum MarkdownDetector {

    /// The combined result of a single detection pass over a log string.
    ///
    /// Both values are computed from one `Document(parsing:)` call — use `detect(_:)`
    /// rather than calling `confidence(_:)` and `looksLikeMarkdown(_:)` separately.
    public struct DetectResult: Sendable {
        /// Raw confidence score (sum of block-type weights plus diversity bonus).
        public let score: Int
        /// Whether the text passes the auto-enable gate described on `detect(_:)`.
        public let looksLikeMarkdown: Bool
    }

    /// Performs a single-pass detection and returns both the raw score and the
    /// auto-enable decision.
    ///
    /// Auto-enable uses a mathematical gate designed to catch short, dense
    /// Markdown responses while still protecting long logs from false positives.
    ///
    /// Mathematical gate:
    /// Requires a minimum score of 3.
    /// Long logs (over 200 lines) must meet a strict density floor (`S / L >= 0.10`).
    /// Short logs (<= 200 lines) can alternatively pass via a cubic curve (`S³ / L >= 1.8`).
    ///
    /// Where:
    /// - `S` = raw score
    /// - `L` = total line count (`max(lines, 1)`)
    ///
    /// The density floor stops a 2000-line build log with one fenced block from
    /// auto-rendering. The cubic bypass catches short, dense Markdown — a five-line
    /// fenced Swift block scores 4 and would fail a flat `>= 6` threshold.
    ///
    /// Prefer this over calling `confidence(_:)` + `looksLikeMarkdown(_:)` in
    /// sequence — those each call `Document(parsing:)` internally, so using both
    /// doubles the parse work on every log load.
    ///
    /// - Parameter text: ANSI-stripped log text (see type-level doc for contract).
    /// - Returns: A `DetectResult` with the raw score and the boolean gate decision.
    public static func detect(_ text: String) -> DetectResult {
        // Empty input is a valid caller-side condition (e.g. result.text == nil coalesced to "").
        // Short-circuit before Document(parsing:) — an empty AST always scores 0.
        guard !text.isEmpty else { return DetectResult(score: 0, looksLikeMarkdown: false) }
        let doc = Document(parsing: text)
        var score = 0
        var blockTypes = Set<String>()

        for child in doc.children {
            switch child {
            case let cb as CodeBlock:
                score += (cb.language?.isEmpty == false) ? 4 : 1
                blockTypes.insert("code")
            case is Heading:
                score += 2
                blockTypes.insert("heading")
            case is Table:
                score += 3
                blockTypes.insert("table")
            case is UnorderedList, is OrderedList:
                score += 1
                blockTypes.insert("list")
            case is BlockQuote:
                score += 1
                blockTypes.insert("blockquote")
            case let para as Paragraph where para.plainText.count > 80:
                score += 2
                blockTypes.insert("prose")
            default:
                break
            }
        }
        if blockTypes.count >= 3 { score += 3 } // diversity bonus

        let lines = max(text.components(separatedBy: "\n").count, 1)
        // Computed in Double, not Int: `score * score * score` overflows and traps
        // for scores at or above 2_097_152, which a ~5 MB heading-dense log reaches.
        let rawScore = Double(score)
        let density = rawScore / Double(lines)
        let cubic = rawScore * rawScore * rawScore / Double(lines)
        // The cubic bypass is capped at 200 lines so it can only rescue genuinely
        // short documents; anything longer has to satisfy the density floor.
        let autoEnable = score >= 3 && (density >= 0.10 || (cubic >= 1.8 && lines <= 200))
        return DetectResult(score: score, looksLikeMarkdown: autoEnable)
    }

    /// Returns a raw integer score reflecting how markdown-like `text` is.
    ///
    /// Scoring is intentionally top-level only (`doc.children`, not recursive)
    /// so deeply nested inline markup in a plain prose log doesn't trigger
    /// false positives. A diversity bonus (+3) is added when three or more
    /// distinct block types appear.
    ///
    /// The score on its own does not decide auto-render; `detect(_:)` applies the
    /// gate to it.
    ///
    /// - Note: Prefer `detect(_:)` when you need both the score and the boolean.
    ///   This function and `looksLikeMarkdown(_:)` each call `detect(_:)`, so using
    ///   both at one call site parses the document twice.
    public static func confidence(_ text: String) -> Int {
        detect(text).score
    }

    /// Extracts top-level fenced code blocks and their language hints.
    ///
    /// Independent of the `MarkdownBlock` pipeline: this re-parses `text` and reads
    /// fences straight off the AST, for callers that want the code without building
    /// a full block model.
    ///
    /// Nothing inside the package calls it, so it will look like dead code. It is
    /// published API — removing it is a source-breaking change for consumers.
    ///
    /// - Parameter text: Raw log text, ANSI-stripped.
    /// - Returns: Array of `(code, language)` tuples; `language` is `nil` when
    ///   no language tag was present on the fence.
    public static func codeBlocks(in text: String) -> [(code: String, language: String?)] {
        let doc = Document(parsing: text)
        var results: [(code: String, language: String?)] = []
        for child in doc.children {
            if let block = child as? CodeBlock {
                results.append((block.code, block.language))
            }
        }
        return results
    }

    /// Returns `true` when `text` is likely markdown and should auto-render.
    ///
    /// `detect(_:)` owns the gate and documents it; this is a convenience wrapper
    /// over the same call.
    ///
    /// - Note: Prefer `detect(_:)` when you need both the score and the boolean —
    ///   reaching for this wrapper as well parses the document a second time.
    public static func looksLikeMarkdown(_ text: String) -> Bool {
        detect(text).looksLikeMarkdown
    }
}
