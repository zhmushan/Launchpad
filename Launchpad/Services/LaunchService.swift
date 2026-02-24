//
//  LaunchService.swift
//  Launchpad
//

import AppKit
import Foundation

@MainActor
final class LaunchService {
    static let shared = LaunchService()

    private init() {}

    func launch(_ app: AppItem) {
        NSWorkspace.shared.openApplication(
            at: app.path,
            configuration: NSWorkspace.OpenConfiguration()
        ) { _, error in
            if let error = error {
                print("Failed to launch \(app.name): \(error)")
            }
        }
    }

    func launchByBundleIdentifier(_ bundleIdentifier: String) {
        guard let url = NSWorkspace.shared.urlForApplication(
            withBundleIdentifier: bundleIdentifier
        ) else {
            print("Application not found: \(bundleIdentifier)")
            return
        }

        NSWorkspace.shared.openApplication(
            at: url,
            configuration: NSWorkspace.OpenConfiguration()
        ) { _, error in
            if let error = error {
                print("Failed to launch \(bundleIdentifier): \(error)")
            }
        }
    }
}
