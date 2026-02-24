//
//  PersistenceService.swift
//  Launchpad
//

import Foundation

actor PersistenceService {
    static let shared = PersistenceService()

    private let fileURL: URL = {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first!
        let appDirectory = appSupport.appendingPathComponent("Launchpad")
        try? FileManager.default.createDirectory(at: appDirectory, withIntermediateDirectories: true)
        return appDirectory.appendingPathComponent("layout.json")
    }()

    func save(pages: [LaunchpadPage]) async throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(pages)
        try data.write(to: fileURL)
    }

    func load() async throws -> [LaunchpadPage]? {
        guard FileManager.default.fileExists(atPath: fileURL.path) else {
            return nil
        }

        let data = try Data(contentsOf: fileURL)
        let decoder = JSONDecoder()
        return try decoder.decode([LaunchpadPage].self, from: data)
    }

    func clear() async throws {
        try FileManager.default.removeItem(at: fileURL)
    }
}
