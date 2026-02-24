//
//  IconCacheService.swift
//  Launchpad
//

import AppKit
import Foundation

actor IconCacheService {
    static let shared = IconCacheService()

    private var cache: [String: NSImage] = [:]
    private let maxCacheSize = 200

    func icon(for app: AppItem, size: CGFloat = 64) async -> NSImage {
        let cacheKey = "\(app.bundleIdentifier)_\(Int(size))"

        if let cached = cache[cacheKey] {
            return cached
        }

        let icon = NSWorkspace.shared.icon(forFile: app.path.path)
        icon.size = NSSize(width: size, height: size)

        if cache.count >= maxCacheSize {
            cache.removeAll()
        }

        cache[cacheKey] = icon
        return icon
    }

    func preloadIcons(for apps: [AppItem], size: CGFloat = 64) async {
        for app in apps {
            _ = await icon(for: app, size: size)
        }
    }

    func clearCache() {
        cache.removeAll()
    }
}
