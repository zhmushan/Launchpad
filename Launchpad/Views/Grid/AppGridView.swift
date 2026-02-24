//
//  AppGridView.swift
//  Launchpad
//

import SwiftUI

struct AppGridView: View {
    let page: LaunchpadPage
    let pageIndex: Int
    var viewModel: LaunchpadViewModel
    var dragDropViewModel: DragDropViewModel
    var gridLayout: GridLayoutViewModel

    var body: some View {
        LazyVGrid(columns: gridLayout.columns, spacing: gridLayout.verticalSpacing) {
            ForEach(Array(page.items.enumerated()), id: \.element.id) { index, item in
                GridItemView(
                    item: item,
                    index: index,
                    pageIndex: pageIndex,
                    viewModel: viewModel,
                    dragDropViewModel: dragDropViewModel,
                    gridLayout: gridLayout
                )
            }
        }
        .padding(.horizontal, 80)
        .padding(.vertical, 40)
    }
}
