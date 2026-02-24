//
//  LaunchpadRootView.swift
//  Launchpad
//

import AppKit
import SwiftUI

private let launchpadSurfaceSpace = "launchpad-surface"
private let launchpadRootSpace = "launchpad-root"

struct LaunchpadRootView: View {
    @Bindable var viewModel: LaunchpadViewModel
    let onDismiss: () -> Void

    @FocusState private var isSearchFocused: Bool
    @GestureState private var pagingDragOffset: CGFloat = 0

    @State private var dragSession: DragSession?
    @State private var folderDragSession: FolderDragSession?
    @State private var pagerSize: CGSize = .zero
    @State private var surfaceFrameInRoot: CGRect = .zero
    @State private var folderPanelFrameInRoot: CGRect = .zero
    @State private var edgePagingTask: Task<Void, Never>?
    @State private var edgePagingDirection: Int?

    @State private var folderNameDraft: String = ""
    @FocusState private var isFolderNameFocused: Bool
    @State private var launchingAppID: UUID?
    @State private var appLaunchTask: Task<Void, Never>?

    private var isSearching: Bool {
        !viewModel.searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var canSwipePages: Bool {
        !isSearching
            && dragSession == nil
            && folderDragSession == nil
            && viewModel.expandedFolder == nil
    }

    var body: some View {
        GeometryReader { proxy in
            let layoutGuide = LaunchpadLayoutGuide(windowSize: proxy.size)
            ZStack {
                VisualEffectBackground()
                    .ignoresSafeArea()

                Color.black.opacity(viewModel.isVisible ? 0.15 : 0)
                    .ignoresSafeArea()
                    .animation(
                        viewModel.isVisible ? AnimationConstants.showAnimation : AnimationConstants.hideAnimation,
                        value: viewModel.isVisible
                    )

                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard dragSession == nil, folderDragSession == nil else { return }
                        if viewModel.expandedFolder != nil {
                            viewModel.closeFolder()
                        } else {
                            onDismiss()
                        }
                    }

                VStack(spacing: 0) {
                    Spacer().frame(height: layoutGuide.topSpacing)

                    searchBar(width: layoutGuide.searchBarWidth)

                    Spacer().frame(height: layoutGuide.searchToGridSpacing)

                    surface
                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                    if viewModel.totalPages > 1 && !isSearching {
                        pageIndicators
                            .padding(.bottom, layoutGuide.pageIndicatorBottomPadding)
                    }
                }
                .padding(.horizontal, layoutGuide.horizontalPadding)
                .compositingGroup()
                .opacity(viewModel.isVisible ? 1 : 0)
                .scaleEffect(viewModel.isVisible ? 1 : 1.015)
                .offset(y: viewModel.isVisible ? 0 : 8)
                .animation(
                    viewModel.isVisible ? AnimationConstants.showAnimation : AnimationConstants.hideAnimation,
                    value: viewModel.isVisible
                )

                if let folder = viewModel.expandedFolder {
                    folderOverlay(folder, containerSize: proxy.size)
                }

                if let folderDragSession {
                    DragPreviewTile(item: .app(folderDragSession.app), iconSize: layoutGuide.dragPreviewIconSize)
                        .position(folderDragSession.currentLocation)
                        .zIndex(360)
                        .allowsHitTesting(false)
                }

                if let hint = dragHintText {
                    DragHintBadge(text: hint)
                        .transition(.opacity.combined(with: .scale(scale: 0.95)))
                        .zIndex(380)
                        .allowsHitTesting(false)
                }
            }
            .coordinateSpace(name: launchpadRootSpace)
            .onChange(of: viewModel.expandedFolderID) { oldFolderID, newFolderID in
                if let oldFolderID, newFolderID == nil {
                    commitFolderNameIfNeeded(folderID: oldFolderID)
                    cancelEdgePaging()
                }

                guard let folderID = newFolderID else {
                    folderNameDraft = ""
                    folderDragSession = nil
                    folderPanelFrameInRoot = .zero
                    return
                }

                if let folder = viewModel.expandedFolder, folder.id == folderID {
                    folderNameDraft = folder.name
                }
            }
            .onDisappear {
                cancelEdgePaging()
                folderDragSession = nil
                appLaunchTask?.cancel()
                appLaunchTask = nil
                launchingAppID = nil
            }
            .onChange(of: viewModel.isVisible) { _, isVisible in
                if isVisible {
                    appLaunchTask?.cancel()
                    appLaunchTask = nil
                    launchingAppID = nil
                }
            }
        }
    }

    private func searchBar(width: CGFloat) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.white.opacity(0.65))

            TextField("Search", text: $viewModel.searchText)
                .textFieldStyle(.plain)
                .foregroundStyle(.white)
                .focused($isSearchFocused)

            if !viewModel.searchText.isEmpty {
                Button {
                    viewModel.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.white.opacity(0.65))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 11)
        .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 12))
        .frame(width: width)
        .onTapGesture {
            isSearchFocused = true
        }
    }

    @ViewBuilder
    private var surface: some View {
        GeometryReader { surfaceProxy in
            let surfaceSize = surfaceProxy.size
            let frameInRoot = surfaceProxy.frame(in: .named(launchpadRootSpace))

            Group {
                if viewModel.isLoading && viewModel.pages.isEmpty {
                    VStack(spacing: 14) {
                        ProgressView()
                            .controlSize(.large)
                        Text("Loading applications...")
                            .foregroundStyle(.white.opacity(0.75))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if isSearching {
                    searchResults(size: surfaceSize)
                } else {
                    pager(size: surfaceSize)
                }
            }
            .onAppear {
                surfaceFrameInRoot = frameInRoot
            }
            .onChange(of: frameInRoot) { _, newFrame in
                surfaceFrameInRoot = newFrame
            }
        }
    }

    private func pager(size: CGSize) -> some View {
        let metrics = GridMetrics(pageSize: size, verticalMode: .center)

        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(Array(viewModel.pages.enumerated()), id: \.element.id) { index, page in
                    pageGrid(page: page, pageIndex: index, metrics: metrics)
                        .frame(width: size.width, height: size.height)
                }
            }
            .offset(x: -CGFloat(viewModel.currentPageIndex) * size.width + (canSwipePages ? pagingDragOffset : 0))
            .animation(AnimationConstants.pageTransition, value: viewModel.currentPageIndex)

            if let draggedItem = draggedItem,
               let session = dragSession {
                DragPreviewTile(item: draggedItem, iconSize: metrics.iconSize)
                    .position(session.currentLocation)
                    .zIndex(300)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(Rectangle())
        .coordinateSpace(name: launchpadSurfaceSpace)
        .gesture(pageSwipeGesture(pageWidth: size.width))
        .onTapGesture {
            guard dragSession == nil, folderDragSession == nil, viewModel.expandedFolder == nil else { return }
            onDismiss()
        }
        .onAppear {
            pagerSize = size
        }
        .onChange(of: size) { _, newSize in
            pagerSize = newSize
        }
    }

    private func pageGrid(page: LaunchpadPage, pageIndex: Int, metrics: GridMetrics) -> some View {
        ZStack(alignment: .topLeading) {
            if let frame = placeholderFrame(pageIndex: pageIndex, metrics: metrics) {
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.16))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14)
                            .stroke(.white.opacity(0.35), lineWidth: 1)
                    )
                    .frame(width: frame.width - 6, height: frame.height - 6)
                    .position(x: frame.midX, y: frame.midY)
                    .zIndex(20)
            }

            ForEach(Array(page.items.enumerated()), id: \.element.id) { itemIndex, item in
                let liveItem = viewModel.item(withID: item.id) ?? item
                let frame = metrics.frame(for: itemIndex)
                let isDraggingThisItem = dragSession?.itemID == liveItem.id
                let isFolderCandidate = dragSession?.folderTargetID == liveItem.id

                LaunchpadTile(
                    item: liveItem,
                    iconSize: metrics.iconSize,
                    cellSize: metrics.cellSize,
                    isLaunching: launchingAppID == liveItem.id
                )
                    .id(liveItem.renderKey)
                    .frame(width: frame.width, height: frame.height)
                    .opacity(isDraggingThisItem ? 0.01 : 1.0)
                    .scaleEffect(isFolderCandidate ? 1.08 : 1.0)
                    .overlay {
                        if isFolderCandidate {
                            RoundedRectangle(cornerRadius: 14)
                                .stroke(.white.opacity(0.92), lineWidth: 2.4)
                                .background(
                                    RoundedRectangle(cornerRadius: 14)
                                        .fill(.white.opacity(0.18))
                                )
                        }
                    }
                    .shadow(
                        color: isFolderCandidate ? .white.opacity(0.2) : .clear,
                        radius: isFolderCandidate ? 12 : 0
                    )
                    .animation(.spring(response: 0.2, dampingFraction: 0.75), value: isFolderCandidate)
                    .position(x: frame.midX, y: frame.midY)
                    .zIndex(isDraggingThisItem ? 0 : 10)
                    .onTapGesture {
                        guard dragSession == nil, launchingAppID == nil else { return }
                        handleTap(for: liveItem)
                    }
                    .simultaneousGesture(
                        dragGesture(
                            for: liveItem,
                            source: .init(pageIndex: pageIndex, itemIndex: itemIndex),
                            metrics: metrics
                        )
                    )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
    }

    private func searchResults(size: CGSize) -> some View {
        let metrics = GridMetrics(pageSize: size, verticalMode: .top)
        let columns = Array(
            repeating: GridItem(.fixed(metrics.cellSize.width), spacing: metrics.horizontalSpacing),
            count: metrics.columns
        )

        return ScrollView(.vertical, showsIndicators: false) {
            if viewModel.filteredApps.isEmpty {
                VStack(spacing: 12) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 42))
                        .foregroundStyle(.white.opacity(0.55))
                    Text("No Results")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
                .frame(maxWidth: .infinity)
                .padding(.top, max(40, min(120, size.height * 0.2)))
            } else {
                LazyVGrid(columns: columns, spacing: metrics.verticalSpacing) {
                    ForEach(viewModel.filteredApps) { app in
                        LaunchpadTile(
                            item: .app(app),
                            iconSize: metrics.iconSize,
                            cellSize: metrics.cellSize,
                            isLaunching: launchingAppID == app.id
                        )
                        .frame(width: metrics.cellSize.width, height: metrics.cellSize.height)
                        .onTapGesture {
                            guard launchingAppID == nil else { return }
                            launchAppWithClickEffect(app)
                        }
                    }
                }
                .padding(.horizontal, metrics.gridOrigin.x)
                .padding(.top, metrics.gridOrigin.y)
                .padding(.bottom, 36)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard dragSession == nil, folderDragSession == nil, viewModel.expandedFolder == nil else { return }
            onDismiss()
        }
    }

    private var pageIndicators: some View {
        HStack(spacing: 10) {
            ForEach(0..<viewModel.totalPages, id: \.self) { index in
                Circle()
                    .fill(index == viewModel.currentPageIndex ? .white : .white.opacity(0.35))
                    .frame(
                        width: index == viewModel.currentPageIndex ? 9 : 7,
                        height: index == viewModel.currentPageIndex ? 9 : 7
                    )
                    .onTapGesture {
                        viewModel.goToPage(index)
                    }
            }
        }
        .onTapGesture {}
    }

    private func folderOverlay(_ folder: AppFolder, containerSize: CGSize) -> some View {
        let layout = FolderOverlayLayout(containerSize: containerSize)

        return ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()
                .onTapGesture {
                    guard folderDragSession == nil else { return }
                    commitFolderNameIfNeeded(folderID: folder.id)
                    viewModel.closeFolder()
                }

            VStack(spacing: layout.verticalSpacing) {
                TextField("Folder Name", text: $folderNameDraft)
                    .textFieldStyle(.plain)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 12)
                    .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 10))
                    .frame(maxWidth: layout.titleFieldWidth)
                    .focused($isFolderNameFocused)
                    .onSubmit {
                        commitFolderNameIfNeeded(folderID: folder.id)
                        isFolderNameFocused = false
                    }

                Text("Drag apps out of this folder to ungroup")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))

                ScrollView(.vertical, showsIndicators: false) {
                    LazyVGrid(columns: layout.gridColumns, spacing: layout.gridSpacing) {
                        ForEach(folder.apps) { app in
                            let isDraggingThisApp = folderDragSession?.app.id == app.id
                            LaunchpadTile(
                                item: .app(app),
                                iconSize: layout.tileIconSize,
                                cellSize: layout.tileCellSize,
                                isLaunching: launchingAppID == app.id
                            )
                            .frame(width: layout.tileCellSize.width, height: layout.tileCellSize.height)
                            .opacity(isDraggingThisApp ? 0.01 : 1)
                            .scaleEffect(isDraggingThisApp ? 0.94 : 1)
                            .animation(.easeOut(duration: 0.15), value: isDraggingThisApp)
                            .onTapGesture {
                                guard folderDragSession == nil, launchingAppID == nil else { return }
                                launchAppWithClickEffect(app)
                            }
                            .highPriorityGesture(
                                folderAppDragGesture(app: app, folderID: folder.id)
                            )
                        }
                    }
                    .padding(.horizontal, layout.contentHorizontalPadding)
                    .padding(.vertical, layout.contentVerticalPadding)
                }
                .scrollDisabled(folderDragSession != nil)
                .frame(maxHeight: layout.maxGridHeight)
            }
            .padding(layout.panelPadding)
            .background(
                RoundedRectangle(cornerRadius: 26)
                    .fill(.ultraThinMaterial)
                    .overlay(
                        RoundedRectangle(cornerRadius: 26)
                            .stroke(.white.opacity(0.2), lineWidth: 1)
                    )
            )
            .shadow(color: .black.opacity(0.28), radius: 22, x: 0, y: 14)
            .frame(maxWidth: layout.panelMaxWidth)
            .background(
                GeometryReader { panelProxy in
                    Color.clear.preference(
                        key: FolderPanelFramePreferenceKey.self,
                        value: panelProxy.frame(in: .named(launchpadRootSpace))
                    )
                }
            )
            .onPreferenceChange(FolderPanelFramePreferenceKey.self) { newFrame in
                folderPanelFrameInRoot = newFrame
            }
            .onTapGesture {}
        }
        .transition(.opacity.combined(with: .scale(scale: 0.95)))
    }

    private func handleTap(for item: LaunchpadItem) {
        switch item {
        case .app(let app):
            launchAppWithClickEffect(app)
        case .folder(let folder):
            folderNameDraft = folder.name
            viewModel.openFolder(folder)
        }
    }

    private func launchAppWithClickEffect(_ app: AppItem) {
        appLaunchTask?.cancel()
        launchingAppID = app.id

        appLaunchTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(95))
            guard !Task.isCancelled else { return }
            viewModel.launchApp(app)
            onDismiss()
            try? await Task.sleep(for: .milliseconds(160))
            guard !Task.isCancelled else { return }
            if launchingAppID == app.id {
                launchingAppID = nil
            }
            appLaunchTask = nil
        }
    }

    private var dragHintText: String? {
        if let folderDragSession {
            return folderDragSession.isOutsidePanel
                ? "Release to move app out of folder"
                : "Drag outside this folder to ungroup"
        }

        if dragSession?.folderTargetID != nil {
            return "Release to group"
        }

        return nil
    }

    private func folderAppDragGesture(app: AppItem, folderID: UUID) -> some Gesture {
        LongPressGesture(minimumDuration: 0.12)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(launchpadRootSpace)))
            .onChanged { value in
                guard viewModel.expandedFolderID == folderID, dragSession == nil else { return }
                switch value {
                case .second(true, let drag?):
                    updateFolderDragSession(app: app, folderID: folderID, location: drag.location)
                default:
                    break
                }
            }
            .onEnded { value in
                guard viewModel.expandedFolderID == folderID, dragSession == nil else { return }
                switch value {
                case .second(true, let drag?):
                    finishFolderDrag(app: app, folderID: folderID, finalLocation: drag.location)
                case .second(true, nil):
                    finishFolderDrag(app: app, folderID: folderID, finalLocation: folderDragSession?.currentLocation)
                default:
                    break
                }
            }
    }

    private func updateFolderDragSession(app: AppItem, folderID: UUID, location: CGPoint) {
        if folderDragSession == nil {
            withAnimation(.easeOut(duration: 0.12)) {
                folderDragSession = FolderDragSession(
                    app: app,
                    folderID: folderID,
                    startLocation: location,
                    currentLocation: location,
                    isOutsidePanel: false
                )
            }
        }

        guard var session = folderDragSession,
              session.app.id == app.id,
              session.folderID == folderID else {
            return
        }

        session.currentLocation = location
        session.isOutsidePanel = isOutsideFolderPanel(location, from: session.startLocation)
        folderDragSession = session
        updateEdgePaging(for: location)
    }

    private func finishFolderDrag(app: AppItem, folderID: UUID, finalLocation: CGPoint?) {
        guard let session = folderDragSession,
              session.app.id == app.id,
              session.folderID == folderID else {
            return
        }
        cancelEdgePaging()

        defer {
            withAnimation(.easeOut(duration: 0.14)) {
                folderDragSession = nil
            }
        }

        let finalPoint = finalLocation ?? session.currentLocation
        let shouldUngroup = isOutsideFolderPanel(finalPoint, from: session.startLocation)
        guard shouldUngroup else { return }

        let destination = ungroupDestination(for: finalPoint)
        guard viewModel.extractAppFromFolder(appID: app.id, folderID: folderID, to: destination) else {
            return
        }

        viewModel.closeFolder()
    }

    private func isOutsideFolderPanel(_ location: CGPoint, from startLocation: CGPoint) -> Bool {
        if !folderPanelFrameInRoot.isEmpty {
            return !folderPanelFrameInRoot.insetBy(dx: 8, dy: 8).contains(location)
        }

        // Geometry fallback: if panel frame isn't available, treat a sufficiently large
        // drag distance as an explicit intent to pull the app out of folder.
        let distance = hypot(location.x - startLocation.x, location.y - startLocation.y)
        return distance > 96
    }

    private func ungroupDestination(for finalLocation: CGPoint?) -> LaunchpadViewModel.ItemLocation? {
        guard let finalLocation else { return nil }
        guard !surfaceFrameInRoot.isEmpty,
              surfaceFrameInRoot.contains(finalLocation),
              viewModel.currentPageIndex >= 0,
              viewModel.currentPageIndex < viewModel.pages.count else {
            return nil
        }

        let localPoint = CGPoint(
            x: finalLocation.x - surfaceFrameInRoot.minX,
            y: finalLocation.y - surfaceFrameInRoot.minY
        )
        let metrics = GridMetrics(pageSize: surfaceFrameInRoot.size, verticalMode: .center)
        let fallbackIndex = viewModel.pages[viewModel.currentPageIndex].items.count
        let resolvedIndex = metrics.index(for: localPoint) ?? metrics.relaxedIndex(for: localPoint) ?? fallbackIndex
        let index = min(resolvedIndex, fallbackIndex)
        return LaunchpadViewModel.ItemLocation(pageIndex: viewModel.currentPageIndex, itemIndex: index)
    }

    private func dragGesture(
        for item: LaunchpadItem,
        source: LaunchpadViewModel.ItemLocation,
        metrics: GridMetrics
    ) -> some Gesture {
        LongPressGesture(minimumDuration: 0.16)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(launchpadSurfaceSpace)))
            .onChanged { value in
                guard viewModel.expandedFolder == nil, !isSearching, folderDragSession == nil else { return }
                switch value {
                case .second(true, let drag?):
                    updateDragSession(for: item, source: source, location: drag.location, metrics: metrics)
                default:
                    break
                }
            }
            .onEnded { value in
                guard viewModel.expandedFolder == nil, !isSearching, folderDragSession == nil else { return }
                switch value {
                case .second(true, let drag?):
                    finishDrag(at: drag.location)
                case .second(true, nil):
                    finishDrag(at: dragSession?.currentLocation)
                default:
                    break
                }
            }
    }

    private func updateDragSession(
        for item: LaunchpadItem,
        source: LaunchpadViewModel.ItemLocation,
        location: CGPoint,
        metrics: GridMetrics
    ) {
        if dragSession == nil {
            withAnimation(.easeOut(duration: 0.15)) {
                dragSession = DragSession(
                    itemID: item.id,
                    source: source,
                    currentLocation: location,
                    hoverPageIndex: viewModel.currentPageIndex,
                    hoverItemIndex: source.itemIndex,
                    folderTargetID: nil
                )
            }
        }

        guard var session = dragSession, session.itemID == item.id else { return }
        session.currentLocation = location

        let hoverResult = hoverTarget(at: location, metrics: metrics, draggedItemID: item.id)
        session.hoverPageIndex = hoverResult.pageIndex
        session.hoverItemIndex = hoverResult.insertionIndex
        session.folderTargetID = hoverResult.folderTargetID

        dragSession = session
        updateEdgePaging(for: location)
    }

    private func finishDrag(at _: CGPoint?) {
        guard let session = dragSession else { return }
        cancelEdgePaging()

        defer {
            withAnimation(.easeOut(duration: 0.15)) {
                dragSession = nil
            }
        }

        if let folderTargetID = session.folderTargetID,
           folderTargetID != session.itemID,
           let targetItem = viewModel.item(withID: folderTargetID) {
            switch targetItem {
            case .app:
                if viewModel.createFolder(draggedItemID: session.itemID, targetItemID: folderTargetID) {
                    return
                }
            case .folder(let folder):
                if viewModel.addAppToFolder(draggedItemID: session.itemID, folderID: folder.id) {
                    return
                }
            }
        }

        let pageIndex = max(0, min(session.hoverPageIndex, max(0, viewModel.totalPages - 1)))
        let index = max(0, session.hoverItemIndex ?? 0)
        let destination = LaunchpadViewModel.ItemLocation(pageIndex: pageIndex, itemIndex: index)
        _ = viewModel.moveItem(withID: session.itemID, to: destination)
    }

    private func hoverTarget(at location: CGPoint, metrics: GridMetrics, draggedItemID: UUID) -> HoverResult {
        let pageIndex = viewModel.currentPageIndex
        guard pageIndex >= 0 && pageIndex < viewModel.pages.count else {
            return HoverResult(pageIndex: pageIndex, insertionIndex: 0, folderTargetID: nil)
        }

        let items = viewModel.pages[pageIndex].items
        guard let rawIndex = metrics.index(for: location) else {
            return HoverResult(pageIndex: pageIndex, insertionIndex: items.count, folderTargetID: nil)
        }

        let clampedIndex = min(max(rawIndex, 0), metrics.capacity - 1)
        guard clampedIndex < items.count else {
            return HoverResult(pageIndex: pageIndex, insertionIndex: items.count, folderTargetID: nil)
        }

        let targetItem = items[clampedIndex]
        let frame = metrics.frame(for: clampedIndex)
        let inFolderZone = frame.insetBy(dx: frame.width * 0.18, dy: frame.height * 0.2).contains(location)

        if inFolderZone,
           draggedItemID != targetItem.id,
           canDropIntoFolderZone(draggedItemID: draggedItemID, target: targetItem) {
            return HoverResult(pageIndex: pageIndex, insertionIndex: clampedIndex, folderTargetID: targetItem.id)
        }

        let insertAfter = location.x > frame.midX
        let insertionIndex = min(clampedIndex + (insertAfter ? 1 : 0), items.count)
        return HoverResult(pageIndex: pageIndex, insertionIndex: insertionIndex, folderTargetID: nil)
    }

    private func canDropIntoFolderZone(draggedItemID: UUID, target: LaunchpadItem) -> Bool {
        guard let draggedItem = viewModel.item(withID: draggedItemID), case .app = draggedItem else {
            return false
        }

        switch target {
        case .app:
            return true
        case .folder:
            return true
        }
    }

    private func placeholderFrame(pageIndex: Int, metrics: GridMetrics) -> CGRect? {
        guard let session = dragSession,
              session.hoverPageIndex == pageIndex,
              session.folderTargetID == nil,
              let index = session.hoverItemIndex else {
            return nil
        }

        let clampedIndex = min(max(index, 0), metrics.capacity - 1)
        return metrics.frame(for: clampedIndex)
    }

    private var draggedItem: LaunchpadItem? {
        guard let itemID = dragSession?.itemID else { return nil }
        return viewModel.item(withID: itemID)
    }

    private func pageSwipeGesture(pageWidth: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .named(launchpadSurfaceSpace))
            .updating($pagingDragOffset) { value, state, _ in
                guard canSwipePages else { return }
                guard abs(value.translation.width) > abs(value.translation.height) else { return }
                state = value.translation.width
            }
            .onEnded { value in
                guard canSwipePages else { return }
                guard abs(value.translation.width) > abs(value.translation.height) else { return }

                let threshold = max(36, pageWidth * 0.08)
                let predicted = value.predictedEndTranslation.width

                if predicted < -threshold || value.translation.width < -(threshold * 0.7) {
                    viewModel.nextPage()
                } else if predicted > threshold || value.translation.width > (threshold * 0.7) {
                    viewModel.previousPage()
                }
            }
    }

    private func updateEdgePaging(for location: CGPoint) {
        let hasGridDrag = dragSession != nil
        let hasFolderDragOutsidePanel = folderDragSession?.isOutsidePanel == true

        guard hasGridDrag || hasFolderDragOutsidePanel else {
            cancelEdgePaging()
            return
        }

        let triggerDistance: CGFloat = 44
        if location.x < triggerDistance, viewModel.currentPageIndex > 0 {
            startEdgePaging(direction: -1)
        } else if location.x > max(0, pagerSize.width - triggerDistance),
                  viewModel.currentPageIndex < viewModel.totalPages - 1 {
            startEdgePaging(direction: 1)
        } else {
            cancelEdgePaging()
        }
    }

    private func startEdgePaging(direction: Int) {
        guard edgePagingDirection != direction else { return }
        cancelEdgePaging()
        edgePagingDirection = direction

        edgePagingTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(220))
            while !Task.isCancelled {
                let hasGridDrag = dragSession != nil
                let hasFolderDragOutsidePanel = folderDragSession?.isOutsidePanel == true
                guard hasGridDrag || hasFolderDragOutsidePanel else {
                    break
                }

                if direction < 0 {
                    viewModel.previousPage()
                } else {
                    viewModel.nextPage()
                }

                if (direction < 0 && viewModel.currentPageIndex == 0)
                    || (direction > 0 && viewModel.currentPageIndex == viewModel.totalPages - 1) {
                    break
                }

                try? await Task.sleep(for: .milliseconds(260))
            }

            edgePagingDirection = nil
            edgePagingTask = nil
        }
    }

    private func cancelEdgePaging() {
        edgePagingTask?.cancel()
        edgePagingTask = nil
        edgePagingDirection = nil
    }

    private func commitFolderNameIfNeeded(folderID: UUID) {
        let trimmed = folderNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        folderNameDraft = trimmed
        viewModel.renameFolder(folderID: folderID, to: trimmed)
    }
}

private struct HoverResult {
    let pageIndex: Int
    let insertionIndex: Int
    let folderTargetID: UUID?
}

private struct DragSession {
    let itemID: UUID
    let source: LaunchpadViewModel.ItemLocation
    var currentLocation: CGPoint
    var hoverPageIndex: Int
    var hoverItemIndex: Int?
    var folderTargetID: UUID?
}

private struct FolderDragSession {
    let app: AppItem
    let folderID: UUID
    let startLocation: CGPoint
    var currentLocation: CGPoint
    var isOutsidePanel: Bool
}

private struct LaunchpadLayoutGuide {
    let horizontalPadding: CGFloat
    let topSpacing: CGFloat
    let searchToGridSpacing: CGFloat
    let pageIndicatorBottomPadding: CGFloat
    let searchBarWidth: CGFloat
    let dragPreviewIconSize: CGFloat

    init(windowSize: CGSize) {
        horizontalPadding = max(12, min(34, windowSize.width * 0.018))
        topSpacing = max(12, min(40, windowSize.height * 0.038))
        searchToGridSpacing = max(8, min(28, windowSize.height * 0.024))
        pageIndicatorBottomPadding = max(12, min(36, windowSize.height * 0.032))
        searchBarWidth = max(220, min(420, windowSize.width * 0.24))
        dragPreviewIconSize = max(48, min(72, windowSize.width * 0.042))
    }
}

private struct FolderOverlayLayout {
    let panelMaxWidth: CGFloat
    let panelPadding: CGFloat
    let verticalSpacing: CGFloat
    let titleFieldWidth: CGFloat
    let contentHorizontalPadding: CGFloat
    let contentVerticalPadding: CGFloat
    let maxGridHeight: CGFloat
    let gridSpacing: CGFloat
    let tileCellSize: CGSize
    let tileIconSize: CGFloat
    let gridColumns: [GridItem]

    init(containerSize: CGSize) {
        let maxWidthByScreen = containerSize.width * 0.78
        panelMaxWidth = max(320, min(760, maxWidthByScreen))

        panelPadding = max(16, min(26, containerSize.width * 0.018))
        verticalSpacing = max(10, min(16, containerSize.height * 0.014))
        titleFieldWidth = max(200, min(320, panelMaxWidth * 0.46))
        contentHorizontalPadding = max(14, min(24, panelMaxWidth * 0.032))
        contentVerticalPadding = max(12, min(18, containerSize.height * 0.014))
        maxGridHeight = max(220, min(460, containerSize.height * 0.45))
        gridSpacing = max(10, min(18, panelMaxWidth * 0.02))

        let usableWidth = max(220, panelMaxWidth - contentHorizontalPadding * 2)
        let preferredColumns = max(3, min(6, Int((usableWidth + gridSpacing) / (86 + gridSpacing))))
        let tileWidth = floor((usableWidth - CGFloat(preferredColumns - 1) * gridSpacing) / CGFloat(preferredColumns))
        let finalTileWidth = max(66, min(96, tileWidth))
        let finalTileHeight = max(82, min(116, finalTileWidth * 1.2))

        tileCellSize = CGSize(width: finalTileWidth, height: finalTileHeight)
        tileIconSize = max(42, min(66, finalTileWidth * 0.66))
        gridColumns = Array(repeating: GridItem(.fixed(finalTileWidth), spacing: gridSpacing), count: preferredColumns)
    }
}

private struct GridMetrics {
    enum VerticalMode {
        case center
        case top
    }

    let pageSize: CGSize
    let capacity: Int
    let columns: Int
    let rows: Int

    let horizontalSpacing: CGFloat
    let verticalSpacing: CGFloat
    let cellSize: CGSize
    let iconSize: CGFloat
    let gridOrigin: CGPoint

    init(pageSize: CGSize, verticalMode: VerticalMode) {
        self.pageSize = pageSize
        self.capacity = GridConstants.itemsPerPage

        let horizontalInset = max(14, min(68, pageSize.width * 0.06))
        let verticalInset = max(8, min(34, pageSize.height * 0.06))

        let availableWidth = max(120, pageSize.width - horizontalInset * 2)
        let availableHeight = max(120, pageSize.height - verticalInset * 2)

        let resolvedColumns = GridConstants.columns
        let resolvedRows = GridConstants.rows
        self.columns = resolvedColumns
        self.rows = resolvedRows

        let horizontalSpacing = max(8, min(28, availableWidth * 0.015))
        let verticalSpacing = max(8, min(20, availableHeight * 0.016))

        let rawCellWidth = (availableWidth - horizontalSpacing * CGFloat(resolvedColumns - 1)) / CGFloat(resolvedColumns)
        let rawCellHeight = (availableHeight - verticalSpacing * CGFloat(max(resolvedRows - 1, 0))) / CGFloat(resolvedRows)

        let cellWidth = floor(max(48, min(rawCellWidth, 150)))
        let cellHeight = floor(max(64, min(rawCellHeight, 162)))

        self.horizontalSpacing = horizontalSpacing
        self.verticalSpacing = verticalSpacing
        self.cellSize = CGSize(width: cellWidth, height: cellHeight)
        self.iconSize = min(96, max(28, min(self.cellSize.width, self.cellSize.height) * 0.68))

        let gridWidth = self.cellSize.width * CGFloat(resolvedColumns)
            + horizontalSpacing * CGFloat(resolvedColumns - 1)
        let gridHeight = self.cellSize.height * CGFloat(resolvedRows)
            + verticalSpacing * CGFloat(max(resolvedRows - 1, 0))

        let gridX = max(0, (pageSize.width - gridWidth) * 0.5)
        let centeredY = max(0, (pageSize.height - gridHeight) * 0.5)

        let gridY: CGFloat
        switch verticalMode {
        case .center:
            gridY = centeredY
        case .top:
            gridY = max(verticalInset, min(centeredY, verticalInset * 1.8))
        }

        self.gridOrigin = CGPoint(x: gridX, y: gridY)
    }

    func frame(for index: Int) -> CGRect {
        let row = index / columns
        let column = index % columns

        let x = gridOrigin.x + CGFloat(column) * (cellSize.width + horizontalSpacing)
        let y = gridOrigin.y + CGFloat(row) * (cellSize.height + verticalSpacing)
        return CGRect(x: x, y: y, width: cellSize.width, height: cellSize.height)
    }

    func index(for point: CGPoint) -> Int? {
        let adjustedX = point.x - gridOrigin.x
        let adjustedY = point.y - gridOrigin.y

        guard adjustedX >= 0, adjustedY >= 0 else { return nil }

        let fullCellWidth = cellSize.width + horizontalSpacing
        let fullCellHeight = cellSize.height + verticalSpacing

        let column = Int(adjustedX / fullCellWidth)
        let row = Int(adjustedY / fullCellHeight)

        guard column >= 0,
              column < columns,
              row >= 0,
              row < rows else {
            return nil
        }

        let withinCellX = adjustedX.truncatingRemainder(dividingBy: fullCellWidth)
        let withinCellY = adjustedY.truncatingRemainder(dividingBy: fullCellHeight)

        if withinCellX > cellSize.width || withinCellY > cellSize.height {
            return nil
        }

        return min(row * columns + column, capacity - 1)
    }

    func relaxedIndex(for point: CGPoint) -> Int? {
        let adjustedX = point.x - gridOrigin.x
        let adjustedY = point.y - gridOrigin.y
        guard adjustedX >= 0, adjustedY >= 0 else { return nil }

        let fullCellWidth = cellSize.width + horizontalSpacing
        let fullCellHeight = cellSize.height + verticalSpacing

        let column = Int((adjustedX / fullCellWidth).rounded(.down))
        let row = Int((adjustedY / fullCellHeight).rounded(.down))

        guard column >= 0, column < columns, row >= 0, row < rows else { return nil }
        return min(row * columns + column, capacity - 1)
    }
}

private struct DragHintBadge: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(.black.opacity(0.45), in: Capsule())
            .overlay(
                Capsule()
                    .stroke(.white.opacity(0.25), lineWidth: 1)
            )
            .padding(.top, 118)
    }
}

private struct DragPreviewTile: View {
    let item: LaunchpadItem
    let iconSize: CGFloat

    var body: some View {
        LaunchpadTile(
            item: item,
            iconSize: iconSize,
            cellSize: CGSize(width: iconSize + 34, height: iconSize + 56)
        )
        .scaleEffect(1.07)
        .shadow(color: .black.opacity(0.28), radius: 12, x: 0, y: 8)
    }
}

private struct LaunchpadTile: View {
    let item: LaunchpadItem
    let iconSize: CGFloat
    let cellSize: CGSize
    var isLaunching: Bool = false

    private var labelHeight: CGFloat {
        min(34, max(18, cellSize.height * 0.32))
    }

    private var verticalSpacing: CGFloat {
        min(8, max(3, cellSize.height * 0.07))
    }

    private var labelFontSize: CGFloat {
        min(12, max(9, cellSize.height * 0.12))
    }

    var body: some View {
        VStack(spacing: verticalSpacing) {
            icon
                .frame(width: iconSize, height: iconSize)
                .scaleEffect(isLaunching ? 0.88 : 1.0)
                .overlay {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(.white.opacity(isLaunching ? 0.12 : 0))
                }
                .animation(.timingCurve(0.22, 0.78, 0.24, 1.0, duration: 0.11), value: isLaunching)

            Text(item.name)
                .font(.system(size: labelFontSize, weight: .medium))
                .foregroundStyle(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(width: cellSize.width + 10, height: labelHeight, alignment: .top)
        }
        .opacity(isLaunching ? 0.84 : 1.0)
        .brightness(isLaunching ? -0.08 : 0)
        .animation(.easeOut(duration: 0.1), value: isLaunching)
        .frame(width: cellSize.width, height: cellSize.height)
    }

    @ViewBuilder
    private var icon: some View {
        switch item {
        case .app(let app):
            AppIcon(app: app, size: iconSize)
        case .folder(let folder):
            FolderIcon(folder: folder, size: iconSize)
        }
    }
}

private struct AppIcon: View {
    let app: AppItem
    let size: CGFloat

    @State private var icon: NSImage?

    var body: some View {
        Group {
            if let icon {
                Image(nsImage: icon)
                    .resizable()
                    .aspectRatio(contentMode: .fit)
            } else {
                RoundedRectangle(cornerRadius: 14)
                    .fill(.white.opacity(0.22))
            }
        }
        .frame(width: size, height: size)
        .task(id: "\(app.id)-\(Int(size))") {
            icon = await IconCacheService.shared.icon(for: app, size: size)
        }
    }
}

private struct FolderIcon: View {
    let folder: AppFolder
    let size: CGFloat

    private let columns = 3
    private let rows = 3
    private let spacing: CGFloat = 2
    private let padding: CGFloat = 8

    private var cellSize: CGFloat {
        let available = max(0, size - padding * 2 - spacing * CGFloat(columns - 1))
        return floor(available / CGFloat(columns))
    }

    private var previewApps: [AppItem] {
        Array(folder.previewApps.prefix(rows * columns))
    }

    private func app(at index: Int) -> AppItem? {
        previewApps.indices.contains(index) ? previewApps[index] : nil
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 15)
                .fill(.white.opacity(0.2))

            VStack(spacing: spacing) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: spacing) {
                        ForEach(0..<columns, id: \.self) { column in
                            let index = row * columns + column
                            FolderPreviewCell(app: app(at: index), size: cellSize - 2)
                                .frame(width: cellSize, height: cellSize)
                        }
                    }
                }
            }
            .padding(padding)
        }
        .frame(width: size, height: size)
    }
}

private struct FolderPreviewCell: View {
    let app: AppItem?
    let size: CGFloat

    @State private var icon: NSImage?

    private var taskID: String {
        if let app {
            return "\(app.id.uuidString)-\(Int(size))"
        }
        return "empty-\(Int(size))"
    }

    private var requestedIconSize: CGFloat {
        max(36, min(96, size * 3))
    }

    var body: some View {
        Group {
            if let app {
                if let renderedIcon = icon ?? app.icon {
                    Image(nsImage: renderedIcon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: 4))
                } else {
                    Color.clear
                }
            } else {
                Color.clear
            }
        }
        .frame(width: size, height: size)
        .task(id: taskID) {
            guard let app else {
                icon = nil
                return
            }
            let loaded = await IconCacheService.shared.icon(for: app, size: requestedIconSize)
            guard !Task.isCancelled else { return }
            icon = loaded
        }
    }
}

private struct FolderPanelFramePreferenceKey: PreferenceKey {
    static var defaultValue: CGRect = .zero

    static func reduce(value: inout CGRect, nextValue: () -> CGRect) {
        value = nextValue()
    }
}

struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .fullScreenUI
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {}
}
