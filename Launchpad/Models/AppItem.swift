//
//  AppItem.swift
//  Launchpad
//

import AppKit
import Foundation

struct AppItem: Identifiable, Hashable, Codable {
    let id: UUID
    let name: String
    let bundleIdentifier: String
    let path: URL

    var icon: NSImage? {
        NSWorkspace.shared.icon(forFile: path.path)
    }

    nonisolated init(id: UUID = UUID(), name: String, bundleIdentifier: String, path: URL) {
        self.id = id
        self.name = name
        self.bundleIdentifier = bundleIdentifier
        self.path = path
    }

    enum CodingKeys: String, CodingKey {
        case id, name, bundleIdentifier, path
    }
}
