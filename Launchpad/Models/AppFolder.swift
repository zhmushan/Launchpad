//
//  AppFolder.swift
//  Launchpad
//

import Foundation

struct AppFolder: Identifiable, Hashable, Codable {
    let id: UUID
    var name: String
    var apps: [AppItem]

    init(id: UUID = UUID(), name: String, apps: [AppItem] = []) {
        self.id = id
        self.name = name
        self.apps = apps
    }

    var previewApps: [AppItem] {
        Array(apps.prefix(9))
    }
}
