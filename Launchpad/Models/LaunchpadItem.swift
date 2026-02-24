//
//  LaunchpadItem.swift
//  Launchpad
//

import Foundation

enum LaunchpadItem: Identifiable, Hashable, Codable {
    case app(AppItem)
    case folder(AppFolder)

    var id: UUID {
        switch self {
        case .app(let app): app.id
        case .folder(let folder): folder.id
        }
    }

    var name: String {
        switch self {
        case .app(let app): app.name
        case .folder(let folder): folder.name
        }
    }

    var isFolder: Bool {
        if case .folder = self { return true }
        return false
    }

    var asApp: AppItem? {
        guard case .app(let app) = self else { return nil }
        return app
    }

    var asFolder: AppFolder? {
        guard case .folder(let folder) = self else { return nil }
        return folder
    }

    // UI refresh fingerprint: keeps stable item identity (id) while allowing
    // view subtrees to be rebuilt when folder contents change.
    var renderKey: String {
        switch self {
        case .app(let app):
            return "app:\(app.id.uuidString)"
        case .folder(let folder):
            let appIDs = folder.apps.map(\.id.uuidString).joined(separator: ",")
            return "folder:\(folder.id.uuidString):\(folder.name):\(appIDs)"
        }
    }
}
