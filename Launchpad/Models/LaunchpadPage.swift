//
//  LaunchpadPage.swift
//  Launchpad
//

import Foundation

struct LaunchpadPage: Identifiable, Codable {
    let id: UUID
    var items: [LaunchpadItem]

    init(id: UUID = UUID(), items: [LaunchpadItem] = []) {
        self.id = id
        self.items = items
    }

    var isFull: Bool {
        items.count >= GridConstants.itemsPerPage
    }

    var isEmpty: Bool {
        items.isEmpty
    }
}

enum GridConstants {
    static let columns = 7
    static let rows = 5
    static let itemsPerPage = columns * rows
}
