// MarkdownListView.swift
// MarkdownKit
import SwiftUI

/// Renders one already-parsed list level.
///
/// Nesting is not resolved here. Each item's blocks go back through
/// `MarkdownBlockView` with `listDepth: depth + 1`, and a nested list arrives as
/// another `MarkdownListView`. `depth` only selects the bottom spacing; the visual
/// indent comes from the bullet column of each enclosing level.
@MainActor
public struct MarkdownListView: View {
    /// Each element is the array of blocks inside one list item.
    let items: [[MarkdownBlock]]
    /// `true` for ordered lists, `false` for bullet lists.
    let ordered: Bool
    /// Starting counter for ordered lists (from the `start` attribute).
    let startIndex: Int
    /// Inherited style tokens.
    let style: MarkdownStyle
    /// Nesting depth; 0 = top-level, increments on each nested list.
    let depth: Int

    /// Creates a list view for the given items, ordering, start index, style, and depth.
    public init(
        items: [[MarkdownBlock]],
        ordered: Bool,
        startIndex: Int = 1,
        style: MarkdownStyle,
        depth: Int = 0
    ) {
        self.items = items
        self.ordered = ordered
        self.startIndex = startIndex
        self.style = style
        self.depth = depth
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: style.listItemSpacing) {
            ForEach(items.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(ordered ? "\(startIndex + i)." : "•")
                        .font(style.baseFont)
                        .foregroundColor(style.textSecondary)
                        .frame(minWidth: ordered ? 20 : 10, alignment: .trailing)
                    VStack(alignment: .leading, spacing: style.listItemSpacing) {
                        ForEach(items[i].indices, id: \.self) { j in
                            MarkdownBlockView(
                                block: items[i][j],
                                style: style,
                                listDepth: depth + 1
                            )
                        }
                    }
                }
            }
        }
        .padding(
            .bottom,
            depth == 0 ? style.blockBottomSpacing : style.listItemSpacing
        )
    }
}
