//
//  FolderIconView.swift
//  Launchpad
//

import AppKit
import SwiftUI

struct FolderIconView: View {
    let folder: AppFolder
    let iconSize: CGFloat
    let onTap: () -> Void

    @State private var isPressed = false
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
            .scaleEffect(isPressed ? AnimationConstants.folderPreviewScale : 1.0)
            .animation(AnimationConstants.iconPress, value: isPressed)

            Text(folder.name)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(1)
                .frame(maxWidth: iconSize + 20)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(AnimationConstants.iconPress) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isPressed = false
                onTap()
            }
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
