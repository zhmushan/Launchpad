//
//  FolderExpandedView.swift
//  Launchpad
//

import SwiftUI

struct FolderExpandedView: View {
    let folder: AppFolder
    let gridLayout: GridLayoutViewModel
    let onAppTap: (AppItem) -> Void
    let onClose: () -> Void
    let onRename: (String) -> Void

    @State private var folderName: String
    @State private var isEditingName = false
    @FocusState private var isNameFieldFocused: Bool

    init(
        folder: AppFolder,
        gridLayout: GridLayoutViewModel,
        onAppTap: @escaping (AppItem) -> Void,
        onClose: @escaping () -> Void,
        onRename: @escaping (String) -> Void
    ) {
        self.folder = folder
        self.gridLayout = gridLayout
        self.onAppTap = onAppTap
        self.onClose = onClose
        self.onRename = onRename
        self._folderName = State(initialValue: folder.name)
    }

    private let folderColumns = 4
    private let maxVisibleRows = 3
    private var folderIconSize: CGFloat { gridLayout.iconSize * 0.9 }

    var body: some View {
        ZStack {
            Color.black.opacity(0.5)
                .ignoresSafeArea()
                .onTapGesture {
                    onClose()
                }

            VStack(spacing: 16) {
                if isEditingName {
                    TextField("Folder Name", text: $folderName)
                        .textFieldStyle(.plain)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .frame(maxWidth: 200)
                        .focused($isNameFieldFocused)
                        .onSubmit {
                            isEditingName = false
                            if !folderName.isEmpty && folderName != folder.name {
                                onRename(folderName)
                            }
                        }
                } else {
                    Text(folder.name)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundColor(.white)
                        .onTapGesture {
                            isEditingName = true
                            isNameFieldFocused = true
                        }
                }

                ScrollView {
                    LazyVGrid(
                        columns: Array(repeating: GridItem(.fixed(folderIconSize + 20), spacing: 16), count: folderColumns),
                        spacing: 20
                    ) {
                        ForEach(folder.apps) { app in
                            AppIconView(
                                app: app,
                                iconSize: folderIconSize,
                                onTap: { onAppTap(app) }
                            )
                        }
                    }
                    .padding(24)
                }
                .frame(maxHeight: CGFloat(maxVisibleRows) * (folderIconSize + 60))
            }
            .padding(24)
            .background(
                RoundedRectangle(cornerRadius: 24)
                    .fill(.ultraThinMaterial)
            )
            .frame(maxWidth: 500)
        }
        .transition(.opacity.combined(with: .scale(scale: 0.9)))
    }
}
