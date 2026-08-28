// MarkdownTableCellView.swift
// MarkdownKit
import SwiftUI

/// Renders a single table cell using `InlineTextView`.
///
/// Caps its own width so one long cell cannot push the rest of the table off
/// screen in a narrow panel; the enclosing `ScrollView` in `MarkdownTableView`
/// handles the overflow. Cells wrap vertically rather than truncating.
@MainActor
struct MarkdownTableCellView: View {
    /// Inline nodes forming the cell's content.
    let inlines: [InlineNode]
    /// Column alignment determined by the GFM alignment marker.
    let alignment: MarkdownTableModel.ColumnAlignment
    /// `true` for header row cells; applies bold font weight.
    let isHeader: Bool
    /// Inherited style tokens.
    let style: MarkdownStyle

    private var textAlignment: TextAlignment {
        switch alignment {
        case .center: return .center
        case .right:  return .trailing
        default:      return .leading
        }
    }

    var body: some View {
        InlineTextView(inlines: inlines, style: style)
            .font(isHeader ? style.tableFont.bold() : style.tableFont)
            .foregroundColor(style.textPrimary)
            .multilineTextAlignment(textAlignment)
            // 220 pt is the width cap described in the type doc: wide enough for a
            // typical cell, narrow enough that one long cell cannot dominate the Grid's
            // column measurement. The ternary maps the same four alignment cases as
            // `textAlignment` above, because `frame` takes an `Alignment` rather than
            // a `TextAlignment`.
            .frame(maxWidth: 220, alignment: textAlignment == .trailing ? .trailing : textAlignment == .center ? .center : .leading)
            .padding(style.spacingXS)
            .textSelection(.enabled)
            .fixedSize(horizontal: false, vertical: true)
    }
}
