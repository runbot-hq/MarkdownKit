// MarkdownDetectorTests.swift
// MarkdownKit
import Testing
@testable import MarkdownKit

@Suite("MarkdownDetector")
struct MarkdownDetectorTests {

    private struct ScoreCase {
        let label: String
        let text: String
        let expectedScore: Int
    }

    private struct EnableCase {
        let label: String
        let text: String
        let expected: Bool
    }

    private static let scoringCases: [ScoreCase] = [
        ScoreCase(
            label: "empty",
            text: "",
            expectedScore: 0
        ),
        ScoreCase(
            label: "plain build output",
            text: """
            Building target RunBot
            Compiling Sources/main.swift
            Build complete!
            """,
            expectedScore: 0
        ),
        ScoreCase(
            label: "language code block",
            text: """
            ```swift
            let x = 42
            ```
            """,
            expectedScore: 4
        ),
        ScoreCase(
            label: "plain code block",
            text: """
            ```
            some output
            ```
            """,
            expectedScore: 1
        ),
        ScoreCase(
            label: "heading",
            text: "# Build Summary",
            expectedScore: 2
        ),
        ScoreCase(
            label: "table",
            text: """
            | File | Status |
            |------|--------|
            | main.swift | OK |
            """,
            expectedScore: 3
        ),
        ScoreCase(
            label: "diversity bonus",
            text: """
            # Summary
            - item one
            - item two
            ```swift
            let x = 1
            ```
            """,
            expectedScore: 10
        )
    ]

    private static let plainBuildLog = (0..<50)
        .map { "[2026-08-01T00:00:00Z] Compiling file\($0).swift" }
        .joined(separator: "\n")

    private static let longLowScoreLog = "# Summary\n"
        + (0..<1_990)
        .map { "[build] step \($0)" }
        .joined(separator: "\n")

    private static let autoEnableCases: [EnableCase] = [
        EnableCase(
            label: "short fenced code",
            text: """
            ```swift
            let x = 42
            print(x)
            ```
            """,
            expected: true
        ),
        EnableCase(
            label: "issue 2505 review payload",
            text: """
            Post job cleanup.
            ### Sources/Main.swift
            ✅ No issues.
            ### Sources/StepLog.swift
            ✅ No issues.
            ---
            > 🤖 AI code review
            """,
            expected: true
        ),
        EnableCase(
            label: "rich short review",
            text: """
            ## Code Review
            - Cancel race fixed
            - State identity verified
            ```swift
            task?.cancel()
            ```
            | Check | Result |
            |-------|--------|
            | Tests | ✅ |
            """,
            expected: true
        ),
        EnableCase(
            label: "plain build log",
            text: plainBuildLog,
            expected: false
        ),
        EnableCase(
            label: "long low-score log",
            text: longLowScoreLog,
            expected: false
        )
    ]

    /// Builds a log string with a fully predictable MarkdownDetector score and line count.
    ///
    /// **Score construction** (top-level AST, no diversity bonus fired):
    /// - Each `# H` heading      → +2 pts, 1 source line, followed by 1 blank separator line
    ///   (except the last heading which has no trailing blank).
    /// - One no-language fenced code block at the end → +1 pt.
    ///   Its body is filled with enough lines to reach `targetLines` exactly.
    ///   A code block scores exactly +1 regardless of how many lines it contains,
    ///   so line count is fully controllable without affecting score.
    ///
    /// Score formula: `headings * 2 + 1`  (the +1 is always the code block).
    /// Diversity: headings + code = 2 block types — bonus (+3) needs ≥3, so never fires.
    ///
    /// - Parameters:
    ///   - headings: Number of `# H` heading blocks. Score = headings*2 + 1.
    ///   - lines: Total newline-split line count of the returned string.
    private func makeLog(headings: Int, lines targetLines: Int) -> String {
        // Lines consumed by headings: each heading = 1 line + 1 blank, except last has no blank.
        let headingSourceLines = headings > 0 ? headings * 2 - 1 : 0
        // The code fence itself is 3 lines minimum: opening ```, one body line, closing ```.
        // Body lines = targetLines - headingSourceLines - 1 (blank before fence) - 2 (fence delimiters)
        // We need at least 1 body line, so assert targetLines is large enough.
        let fenceOverhead = (headings > 0 ? 1 : 0) + 2 // blank before fence + ``` open + ``` close
        let bodyLines = max(1, targetLines - headingSourceLines - fenceOverhead)
        var rows: [String] = []
        for index in 0..<headings {
            rows.append("# H")
            if index < headings - 1 { rows.append("") } // blank between headings
        }
        if headings > 0 { rows.append("") }          // blank before code fence
        rows.append("```")                            // fence open (no language → +1)
        for _ in 0..<bodyLines { rows.append(".") }  // body: single-char, no score
        rows.append("```")                            // fence close
        return rows.joined(separator: "\n")
    }

    @Test
    func scoringContract() {
        for testCase in Self.scoringCases {
            let result = MarkdownDetector.detect(testCase.text)
            #expect(result.score == testCase.expectedScore)
        }
    }

    @Test
    func autoEnableContract() {
        for testCase in Self.autoEnableCases {
            let result = MarkdownDetector.detect(testCase.text)
            #expect(result.looksLikeMarkdown == testCase.expected)
        }
    }

    @Test("mathematical auto-enable curve — all six boundary cases")
    func mathematicalBoundaryContract() {
        // 1. Tiny log — headings=0, score=1 (code block only) < 3 minimum → false
        //    lines=3 (```, ., ```). S^3/L = 1/3 = 0.33 but score(1) < 3 → false
        let tiny = makeLog(headings: 0, lines: 3)
        #expect(MarkdownDetector.detect(tiny).score == 1)
        #expect(MarkdownDetector.detect(tiny).looksLikeMarkdown == false)

        // 2. Short dense log — headings=2, score=5, lines=15
        //    Passes on density alone: S/L = 5/15 = 0.333 >= 0.10. The cubic also
        //    clears (125/15 ≈ 8.33), so this case does not isolate the bypass —
        //    case 4 is the one that does.
        let shortDense = makeLog(headings: 2, lines: 15)
        #expect(MarkdownDetector.detect(shortDense).score == 5)
        #expect(MarkdownDetector.detect(shortDense).looksLikeMarkdown == true)

        // 3. Short log failing the curve — headings=2, score=5, lines=70
        //    S^3/L = 125/70 ≈ 1.79 < 1.8 → false
        let shortFailing = makeLog(headings: 2, lines: 70)
        #expect(MarkdownDetector.detect(shortFailing).score == 5)
        #expect(MarkdownDetector.detect(shortFailing).looksLikeMarkdown == false)

        // 4. Medium passing — headings=3, score=7, lines=134
        //    The only case here that isolates the cubic bypass: density fails
        //    (7/134 = 0.052 < 0.10) and S^3/L = 343/134 ≈ 2.56 >= 1.8 → true.
        //    Retune the cubic constant and this is the case that moves.
        let mediumPass = makeLog(headings: 3, lines: 134)
        #expect(MarkdownDetector.detect(mediumPass).score == 7)
        #expect(MarkdownDetector.detect(mediumPass).looksLikeMarkdown == true)

        // 5. Medium log at the line cap — headings=3, score=7, lines=200.
        //    lines <= 200 so the cubic branch applies, but
        //    S^3/L = 343/200 = 1.715 < 1.8 → false
        let mediumFail = makeLog(headings: 3, lines: 200)
        #expect(MarkdownDetector.detect(mediumFail).score == 7)
        #expect(MarkdownDetector.detect(mediumFail).looksLikeMarkdown == false)

        // 6. Massive build log — headings=5, score=11, lines=1000
        //    S^3/L = 1331/1000 = 1.331 < 1.8 → false
        let massive = makeLog(headings: 5, lines: 1000)
        #expect(MarkdownDetector.detect(massive).score == 11)
        #expect(MarkdownDetector.detect(massive).looksLikeMarkdown == false)
    }
}
