//
//  PageContainerView.swift
//  Launchpad
//

import SwiftUI

struct PageContainerView: View {
    var viewModel: LaunchpadViewModel
    var dragDropViewModel: DragDropViewModel
    var gridLayoutViewModel: GridLayoutViewModel

    @GestureState private var dragOffset: CGFloat = 0

    var body: some View {
        GeometryReader { geometry in
            HStack(spacing: 0) {
                ForEach(Array(viewModel.pages.enumerated()), id: \.element.id) { index, page in
                    AppGridView(
                        page: page,
                        pageIndex: index,
                        viewModel: viewModel,
                        dragDropViewModel: dragDropViewModel,
                        gridLayout: gridLayoutViewModel
                    )
                    .frame(width: geometry.size.width)
                }
            }
            .offset(x: -CGFloat(viewModel.currentPageIndex) * geometry.size.width + dragOffset)
            .gesture(
                DragGesture()
                    .updating($dragOffset) { value, state, _ in
                        state = value.translation.width
                    }
                    .onEnded { value in
                        let threshold = geometry.size.width * 0.2
                        let predictedOffset = value.predictedEndTranslation.width

                        if predictedOffset < -threshold {
                            viewModel.nextPage()
                        } else if predictedOffset > threshold {
                            viewModel.previousPage()
                        }
                    }
            )
            .animation(AnimationConstants.pageTransition, value: viewModel.currentPageIndex)
        }
    }
}
