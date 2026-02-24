//
//  LaunchpadViewModel.swift
//  Launchpad
//

import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class LaunchpadViewModel {
    struct ItemLocation: Equatable {
        let pageIndex: Int
        let itemIndex: Int
    }

    var pages: [LaunchpadPage] = []
    var currentPageIndex: Int = 0 {
        didSet {
            guard currentPageIndex != oldValue else { return }
            preloadVisibleIcons()
        }
    }
    var searchText: String = ""
    var isVisible: Bool = false
    var isLoading: Bool = false

    var expandedFolderID: UUID?
    var expandedFolder: AppFolder? {
        get {
            guard let folderID = expandedFolderID else { return nil }
            return folder(withID: folderID)
        }
        set {
            expandedFolderID = newValue?.id
        }
    }

    private let applicationService = ApplicationService.shared
    private let persistenceService = PersistenceService.shared
    private var saveTask: Task<Void, Never>?

    var totalPages: Int {
        pages.count
    }

    var currentPage: LaunchpadPage? {
        guard currentPageIndex >= 0 && currentPageIndex < pages.count else {
            return nil
        }
        return pages[currentPageIndex]
    }

    var filteredApps: [AppItem] {
        let trimmedSearch = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSearch.isEmpty else { return [] }

        let keyword = trimmedSearch.lowercased()
        var matches: [AppItem] = []
        var seenBundleIDs = Set<String>()

        for item in flattenedItems() {
            switch item {
            case .app(let app):
                if app.name.lowercased().contains(keyword), !seenBundleIDs.contains(app.bundleIdentifier) {
                    matches.append(app)
                    seenBundleIDs.insert(app.bundleIdentifier)
                }
            case .folder(let folder):
                for app in folder.apps where app.name.lowercased().contains(keyword) {
                    if !seenBundleIDs.contains(app.bundleIdentifier) {
                        matches.append(app)
                        seenBundleIDs.insert(app.bundleIdentifier)
                    }
                }
            }
        }

        return matches.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    func loadApplications() async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }

        let scannedApps = await applicationService.scanApplications()

        if let savedPages = try? await persistenceService.load(), !savedPages.isEmpty {
            pages = mergeSavedPages(savedPages, with: scannedApps)
        } else {
            let items = scannedApps.map { LaunchpadItem.app($0) }
            pages = pagedItems(from: items, reusePageIDs: pages.map(\.id))
        }

        ensureValidState()
        preloadVisibleIcons()
    }

    func show() {
        isVisible = true
        searchText = ""
        expandedFolderID = nil
    }

    func hide() {
        isVisible = false
        expandedFolderID = nil
    }

    func toggle() {
        isVisible ? hide() : show()
    }

    func nextPage() {
        guard currentPageIndex < pages.count - 1 else { return }
        withAnimation(AnimationConstants.pageTransition) {
            currentPageIndex += 1
        }
    }

    func previousPage() {
        guard currentPageIndex > 0 else { return }
        withAnimation(AnimationConstants.pageTransition) {
            currentPageIndex -= 1
        }
    }

    func goToPage(_ index: Int) {
        guard index >= 0 && index < pages.count else { return }
        withAnimation(AnimationConstants.pageTransition) {
            currentPageIndex = index
        }
    }

    func launchApp(_ app: AppItem) {
        LaunchService.shared.launch(app)
        hide()
    }

    func openFolder(_ folder: AppFolder) {
        withAnimation(AnimationConstants.folderOpen) {
            expandedFolderID = folder.id
        }
    }

    func openFolder(withID folderID: UUID) {
        guard folder(withID: folderID) != nil else { return }
        withAnimation(AnimationConstants.folderOpen) {
            expandedFolderID = folderID
        }
    }

    func closeFolder() {
        withAnimation(AnimationConstants.folderClose) {
            expandedFolderID = nil
        }
    }

    func item(at location: ItemLocation) -> LaunchpadItem? {
        guard location.pageIndex >= 0,
              location.pageIndex < pages.count,
              location.itemIndex >= 0,
              location.itemIndex < pages[location.pageIndex].items.count else {
            return nil
        }
        return pages[location.pageIndex].items[location.itemIndex]
    }

    func item(withID itemID: UUID) -> LaunchpadItem? {
        guard let location = location(of: itemID) else { return nil }
        return item(at: location)
    }

    func location(of itemID: UUID) -> ItemLocation? {
        for (pageIndex, page) in pages.enumerated() {
            if let itemIndex = page.items.firstIndex(where: { $0.id == itemID }) {
                return ItemLocation(pageIndex: pageIndex, itemIndex: itemIndex)
            }
        }
        return nil
    }

    @discardableResult
    func moveItem(withID itemID: UUID, to destination: ItemLocation) -> Bool {
        var flatItems = flattenedItems()
        guard let sourceGlobalIndex = flatItems.firstIndex(where: { $0.id == itemID }) else {
            return false
        }

        let item = flatItems.remove(at: sourceGlobalIndex)
        let unclampedDestination = destination.pageIndex * GridConstants.itemsPerPage + destination.itemIndex
        let destinationGlobalIndex = max(0, min(unclampedDestination, flatItems.count))
        let adjustedDestination = destinationGlobalIndex > sourceGlobalIndex
            ? destinationGlobalIndex - 1
            : destinationGlobalIndex

        flatItems.insert(item, at: max(0, min(adjustedDestination, flatItems.count)))
        applyFlattenedItems(flatItems)
        scheduleSave()
        return true
    }

    @discardableResult
    func createFolder(draggedItemID: UUID, targetItemID: UUID) -> Bool {
        guard draggedItemID != targetItemID else { return false }

        var flatItems = flattenedItems()
        guard let draggedIndex = flatItems.firstIndex(where: { $0.id == draggedItemID }),
              let targetIndex = flatItems.firstIndex(where: { $0.id == targetItemID }),
              case .app(let draggedApp) = flatItems[draggedIndex],
              case .app(let targetApp) = flatItems[targetIndex] else {
            return false
        }

        let firstIndex = min(draggedIndex, targetIndex)
        let secondIndex = max(draggedIndex, targetIndex)

        flatItems.remove(at: secondIndex)
        flatItems.remove(at: firstIndex)

        let folderName = defaultFolderName(from: targetApp.name)
        let folder = AppFolder(name: folderName, apps: [targetApp, draggedApp])
        flatItems.insert(.folder(folder), at: firstIndex)

        applyFlattenedItems(flatItems)
        expandedFolderID = nil
        scheduleSave()
        return true
    }

    @discardableResult
    func addAppToFolder(draggedItemID: UUID, folderID: UUID) -> Bool {
        var flatItems = flattenedItems()

        guard let draggedIndex = flatItems.firstIndex(where: { $0.id == draggedItemID }),
              case .app(let draggedApp) = flatItems[draggedIndex],
              let folderIndex = flatItems.firstIndex(where: {
                  if case .folder(let folder) = $0 {
                      return folder.id == folderID
                  }
                  return false
              }) else {
            return false
        }

        flatItems.remove(at: draggedIndex)
        let adjustedFolderIndex = folderIndex > draggedIndex ? folderIndex - 1 : folderIndex

        guard adjustedFolderIndex >= 0,
              adjustedFolderIndex < flatItems.count,
              case .folder(var folder) = flatItems[adjustedFolderIndex] else {
            return false
        }

        guard !folder.apps.contains(where: { $0.bundleIdentifier == draggedApp.bundleIdentifier }) else {
            return false
        }

        // Keep newly added apps visible in folder thumbnail (first 9 slots).
        let insertionIndex = min(folder.apps.count, 8)
        folder.apps.insert(draggedApp, at: insertionIndex)
        flatItems[adjustedFolderIndex] = .folder(folder)

        applyFlattenedItems(flatItems)
        if expandedFolderID == folderID {
            expandedFolderID = folderID
        }
        scheduleSave()
        return true
    }

    @discardableResult
    func extractAppFromFolder(
        appID: UUID,
        folderID: UUID,
        to destination: ItemLocation? = nil
    ) -> Bool {
        var flatItems = flattenedItems()
        guard let folderIndex = flatItems.firstIndex(where: {
            if case .folder(let folder) = $0 {
                return folder.id == folderID
            }
            return false
        }), case .folder(var folder) = flatItems[folderIndex] else {
            return false
        }

        guard let appIndex = folder.apps.firstIndex(where: { $0.id == appID }) else {
            return false
        }

        let extractedApp = folder.apps.remove(at: appIndex)
        let requestedGlobalIndex: Int = {
            guard let destination else { return folderIndex + 1 }
            return destination.pageIndex * GridConstants.itemsPerPage + destination.itemIndex
        }()

        switch folder.apps.count {
        case 0:
            flatItems.remove(at: folderIndex)
        case 1:
            flatItems[folderIndex] = .app(folder.apps[0])
        default:
            flatItems[folderIndex] = .folder(folder)
        }

        var adjustedGlobalIndex = requestedGlobalIndex
        if folder.apps.isEmpty, requestedGlobalIndex > folderIndex {
            adjustedGlobalIndex -= 1
        }
        adjustedGlobalIndex = max(0, min(adjustedGlobalIndex, flatItems.count))
        flatItems.insert(.app(extractedApp), at: adjustedGlobalIndex)

        applyFlattenedItems(flatItems)

        if expandedFolderID == folderID {
            if folder.apps.count >= 2 {
                expandedFolderID = folderID
            } else {
                expandedFolderID = nil
            }
        }

        scheduleSave()
        return true
    }

    func renameFolder(folderID: UUID, to newName: String) {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        var flatItems = flattenedItems()
        guard let folderIndex = flatItems.firstIndex(where: {
            if case .folder(let folder) = $0 {
                return folder.id == folderID
            }
            return false
        }), case .folder(var folder) = flatItems[folderIndex] else {
            return
        }

        guard folder.name != name else { return }

        folder.name = name
        flatItems[folderIndex] = .folder(folder)

        applyFlattenedItems(flatItems)
        scheduleSave()
    }

    // Compatibility helpers for legacy views.
    func moveItem(from sourceIndex: Int, to destinationIndex: Int, onPage pageIndex: Int) {
        guard pageIndex >= 0 && pageIndex < pages.count else { return }
        let source = ItemLocation(pageIndex: pageIndex, itemIndex: sourceIndex)
        guard let sourceItem = item(at: source) else { return }
        let destination = ItemLocation(pageIndex: pageIndex, itemIndex: destinationIndex)
        _ = moveItem(withID: sourceItem.id, to: destination)
    }

    func createFolder(from firstApp: AppItem, and secondApp: AppItem, at _: Int, onPage _: Int) {
        _ = createFolder(draggedItemID: firstApp.id, targetItemID: secondApp.id)
    }

    func addAppToFolder(_ app: AppItem, folder: AppFolder, onPage _: Int) {
        _ = addAppToFolder(draggedItemID: app.id, folderID: folder.id)
    }

    func renameFolder(_ folder: AppFolder, to newName: String) {
        renameFolder(folderID: folder.id, to: newName)
    }

    private func folder(withID folderID: UUID) -> AppFolder? {
        for item in flattenedItems() {
            if case .folder(let folder) = item, folder.id == folderID {
                return folder
            }
        }
        return nil
    }

    private func defaultFolderName(from baseAppName: String) -> String {
        let trimmed = baseAppName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Folder" : trimmed
    }

    private func flattenedItems() -> [LaunchpadItem] {
        pages.flatMap(\.items)
    }

    private func applyFlattenedItems(_ items: [LaunchpadItem]) {
        let pageIDs = pages.map(\.id)
        pages = pagedItems(from: items, reusePageIDs: pageIDs)
        ensureValidState()
    }

    private func pagedItems(from items: [LaunchpadItem], reusePageIDs: [UUID]) -> [LaunchpadPage] {
        guard !items.isEmpty else {
            let firstPageID = reusePageIDs.first ?? UUID()
            return [LaunchpadPage(id: firstPageID, items: [])]
        }

        var paged: [LaunchpadPage] = []
        var pageIndex = 0
        var cursor = 0

        while cursor < items.count {
            let end = min(cursor + GridConstants.itemsPerPage, items.count)
            let pageItems = Array(items[cursor..<end])
            let pageID = pageIndex < reusePageIDs.count ? reusePageIDs[pageIndex] : UUID()
            paged.append(LaunchpadPage(id: pageID, items: pageItems))
            cursor = end
            pageIndex += 1
        }

        return paged
    }

    private func mergeSavedPages(_ savedPages: [LaunchpadPage], with scannedApps: [AppItem]) -> [LaunchpadPage] {
        var scannedByBundleID: [String: AppItem] = [:]
        for app in scannedApps {
            scannedByBundleID[app.bundleIdentifier] = app
        }

        var mergedItems: [LaunchpadItem] = []
        for page in savedPages {
            for item in page.items {
                switch item {
                case .app(let savedApp):
                    if var scanned = scannedByBundleID.removeValue(forKey: savedApp.bundleIdentifier) {
                        scanned = AppItem(
                            id: savedApp.id,
                            name: scanned.name,
                            bundleIdentifier: scanned.bundleIdentifier,
                            path: scanned.path
                        )
                        mergedItems.append(.app(scanned))
                    }
                case .folder(let savedFolder):
                    var appsInFolder: [AppItem] = []
                    for folderApp in savedFolder.apps {
                        if var scanned = scannedByBundleID.removeValue(forKey: folderApp.bundleIdentifier) {
                            scanned = AppItem(
                                id: folderApp.id,
                                name: scanned.name,
                                bundleIdentifier: scanned.bundleIdentifier,
                                path: scanned.path
                            )
                            appsInFolder.append(scanned)
                        }
                    }
                    if !appsInFolder.isEmpty {
                        mergedItems.append(
                            .folder(AppFolder(id: savedFolder.id, name: savedFolder.name, apps: appsInFolder))
                        )
                    }
                }
            }
        }

        let remainingApps = scannedByBundleID.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
        mergedItems.append(contentsOf: remainingApps.map { .app($0) })

        let reusablePageIDs = savedPages.map(\.id)
        return pagedItems(from: mergedItems, reusePageIDs: reusablePageIDs)
    }

    private func ensureValidState() {
        if pages.isEmpty {
            pages = [LaunchpadPage()]
        }

        if currentPageIndex >= pages.count {
            currentPageIndex = max(0, pages.count - 1)
        }

        if searchText.isEmpty == false, searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            searchText = ""
        }

        if let folderID = expandedFolderID, folder(withID: folderID) == nil {
            expandedFolderID = nil
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        let pagesToPersist = pages

        saveTask = Task { [persistenceService] in
            try? await Task.sleep(for: .milliseconds(220))
            guard !Task.isCancelled else { return }
            try? await persistenceService.save(pages: pagesToPersist)
        }
    }

    private func preloadVisibleIcons() {
        let startPage = max(0, currentPageIndex - 1)
        let endPage = min(pages.count - 1, currentPageIndex + 1)
        guard startPage <= endPage else { return }

        var apps: [AppItem] = []
        for pageIndex in startPage...endPage {
            for item in pages[pageIndex].items {
                switch item {
                case .app(let app):
                    apps.append(app)
                case .folder(let folder):
                    apps.append(contentsOf: folder.previewApps)
                }
            }
        }

        Task {
            await IconCacheService.shared.preloadIcons(for: apps)
        }
    }
}
