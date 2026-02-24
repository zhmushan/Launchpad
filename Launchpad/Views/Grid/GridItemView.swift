//
//  GridItemView.swift
//  Launchpad
//

import AppKit
import SwiftUI

struct GridItemView: View {
    let item: LaunchpadItem
    let index: Int
    let pageIndex: Int
    var viewModel: LaunchpadViewModel
    var dragDropViewModel: DragDropViewModel
    var gridLayout: GridLayoutViewModel

    @State private var isPressed = false

    var body: some View {
        itemContent
            .frame(width: gridLayout.itemSize.width, height: gridLayout.itemSize.height)
            .scaleEffect(isPressed ? 0.95 : 1.0)
            .opacity(isDragging ? 0.5 : 1.0)
            .offset(isDragging ? dragDropViewModel.dragOffset : .zero)
            .background(folderHighlightBackground)
            .contentShape(Rectangle())
            .onTapGesture {
                handleTap()
            }
            .onLongPressGesture(minimumDuration: 0.5, pressing: { pressing in
                withAnimation(.easeInOut(duration: 0.1)) {
                    isPressed = pressing
                }
            }, perform: {
                // Long press completed - start drag mode
                dragDropViewModel.startDrag(item: item, index: index, pageIndex: pageIndex)
            })
            .gesture(
                DragGesture()
                    .onChanged { value in
                        if dragDropViewModel.isDragging && dragDropViewModel.draggedItem?.id == item.id {
                            dragDropViewModel.updateDrag(offset: value.translation)
                            if let hoverIndex = gridLayout.indexFromLocation(value.location, in: .zero) {
                                let targetItem = viewModel.pages[pageIndex].items[safe: hoverIndex]
                                dragDropViewModel.updateHover(index: hoverIndex, pageIndex: pageIndex, targetItem: targetItem)
                            }
                        }
                    }
                    .onEnded { _ in
                        handleDragEnd()
                    }
            )
            .zIndex(isDragging ? 100 : 0)
    }

    @ViewBuilder
    private var itemContent: some View {
        switch item {
        case .app(let app):
            AppItemView(app: app, iconSize: gridLayout.iconSize)
        case .folder(let folder):
            FolderItemView(folder: folder, iconSize: gridLayout.iconSize)
        }
    }

    private var isDragging: Bool {
        dragDropViewModel.isDragging && dragDropViewModel.draggedItem?.id == item.id
    }

    @ViewBuilder
    private var folderHighlightBackground: some View {
        if dragDropViewModel.shouldHighlightForFolder(item: item) {
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.white.opacity(0.2))
                .frame(width: gridLayout.iconSize + 20, height: gridLayout.iconSize + 20)
        }
    }

    private func handleTap() {
        switch item {
        case .app(let app):
            viewModel.launchApp(app)
        case .folder(let folder):
            viewModel.openFolder(folder)
        }
    }

    private func handleDragEnd() {
        guard dragDropViewModel.isDragging,
              let sourceIndex = dragDropViewModel.draggedItemIndex,
              let sourcePageIndex = dragDropViewModel.draggedItemPageIndex else {
            dragDropViewModel.endDrag()
            return
        }

        if dragDropViewModel.isCreatingFolder,
           let targetItem = dragDropViewModel.folderTargetItem,
           case .app(let sourceApp) = dragDropViewModel.draggedItem,
           case .app(let targetApp) = targetItem {
            viewModel.createFolder(
                from: sourceApp,
                and: targetApp,
                at: min(sourceIndex, dragDropViewModel.hoverIndex ?? sourceIndex),
                onPage: sourcePageIndex
            )
        } else if let destIndex = dragDropViewModel.hoverIndex,
                  let destPageIndex = dragDropViewModel.hoverPageIndex,
                  destPageIndex == sourcePageIndex {
            viewModel.moveItem(from: sourceIndex, to: destIndex, onPage: sourcePageIndex)
        }

        dragDropViewModel.endDrag()
    }
}

// Simple view for app item (no gesture handling)
private struct AppItemView: View {
    let app: AppItem
    let iconSize: CGFloat
    @State private var icon: NSImage?

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if let icon = icon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.3))
                }
            }
            .frame(width: iconSize, height: iconSize)

            Text(app.name)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: iconSize + 20)
        }
        .task {
            icon = await IconCacheService.shared.icon(for: app, size: iconSize)
        }
    }
}

// Simple view for folder item (no gesture handling)
private struct FolderItemView: View {
    let folder: AppFolder
    let iconSize: CGFloat
    @State private var previewIcons: [NSImage] = []

    private let previewGridSize = 3
    private var previewIconSize: CGFloat {
        (iconSize - 16) / CGFloat(previewGridSize)
    }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.white.opacity(0.2))
                    .frame(width: iconSize, height: iconSize)

                LazyVGrid(
                    columns: Array(repeating: GridItem(.fixed(previewIconSize), spacing: 2), count: previewGridSize),
                    spacing: 2
                ) {
                    ForEach(0..<min(folder.previewApps.count, 9), id: \.self) { index in
                        if index < previewIcons.count {
                            Image(nsImage: previewIcons[index])
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(width: previewIconSize - 4, height: previewIconSize - 4)
                                .clipShape(RoundedRectangle(cornerRadius: 4))
                        } else {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.gray.opacity(0.3))
                                .frame(width: previewIconSize - 4, height: previewIconSize - 4)
                        }
                    }
                }
                .padding(8)
                .frame(width: iconSize, height: iconSize)
            }

            Text(folder.name)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(maxWidth: iconSize + 20)
        }
        .task {
            await loadPreviewIcons()
        }
    }

    private func loadPreviewIcons() async {
        var icons: [NSImage] = []
        for app in folder.previewApps.prefix(9) {
            let icon = await IconCacheService.shared.icon(for: app, size: previewIconSize)
            icons.append(icon)
        }
        previewIcons = icons
    }
}

extension Array {
    subscript(safe index: Index) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}
