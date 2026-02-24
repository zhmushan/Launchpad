//
//  DragDropViewModel.swift
//  Launchpad
//

import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class DragDropViewModel {
    var isDragging: Bool = false
    var draggedItem: LaunchpadItem?
    var draggedItemIndex: Int?
    var draggedItemPageIndex: Int?
    var dragOffset: CGSize = .zero
    var hoverIndex: Int?
    var hoverPageIndex: Int?

    var isCreatingFolder: Bool = false
    var folderTargetItem: LaunchpadItem?

    func startDrag(item: LaunchpadItem, index: Int, pageIndex: Int) {
        isDragging = true
        draggedItem = item
        draggedItemIndex = index
        draggedItemPageIndex = pageIndex
        dragOffset = .zero
    }

    func updateDrag(offset: CGSize) {
        dragOffset = offset
    }

    func updateHover(index: Int?, pageIndex: Int?, targetItem: LaunchpadItem? = nil) {
        hoverIndex = index
        hoverPageIndex = pageIndex

        if let target = targetItem, !target.isFolder, case .app = draggedItem {
            isCreatingFolder = true
            folderTargetItem = target
        } else {
            isCreatingFolder = false
            folderTargetItem = nil
        }
    }

    func endDrag() {
        isDragging = false
        draggedItem = nil
        draggedItemIndex = nil
        draggedItemPageIndex = nil
        dragOffset = .zero
        hoverIndex = nil
        hoverPageIndex = nil
        isCreatingFolder = false
        folderTargetItem = nil
    }

    func shouldShowPlaceholder(at index: Int, pageIndex: Int) -> Bool {
        guard isDragging,
              let hoverIdx = hoverIndex,
              let hoverPage = hoverPageIndex,
              hoverPage == pageIndex else {
            return false
        }
        return index == hoverIdx && !isCreatingFolder
    }

    func shouldHighlightForFolder(item: LaunchpadItem) -> Bool {
        isCreatingFolder && folderTargetItem?.id == item.id
    }
}
