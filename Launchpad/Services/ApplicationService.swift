//
//  ApplicationService.swift
//  Launchpad
//

import AppKit
import Foundation

actor ApplicationService {
    static let shared = ApplicationService()

    private let applicationDirectories: [URL] = [
        URL(fileURLWithPath: "/Applications"),
        URL(fileURLWithPath: "/System/Applications"),
        URL(fileURLWithPath: "/System/Applications/Utilities"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications")
    ]

    func scanApplications() async -> [AppItem] {
        let existingDirectories = applicationDirectories.filter {
            FileManager.default.fileExists(atPath: $0.path)
        }

        let scanned = await withTaskGroup(of: [AppItem].self) { group in
            for directory in existingDirectories {
                group.addTask {
                    await Self.scanDirectory(directory)
                }
            }

            var allApps: [AppItem] = []
            for await apps in group {
                allApps.append(contentsOf: apps)
            }
            return allApps
        }

        var uniqueApps: [String: AppItem] = [:]
        for app in scanned {
            uniqueApps[app.bundleIdentifier] = app
        }

        return uniqueApps.values.sorted {
            $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
        }
    }

    private static func scanDirectory(_ directory: URL) async -> [AppItem] {
        do {
            let contents = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.isApplicationKey, .isDirectoryKey],
                options: [.skipsHiddenFiles]
            )

            return contents.compactMap { url in
                guard url.pathExtension == "app",
                      let bundle = Bundle(url: url),
                      let bundleIdentifier = bundle.bundleIdentifier else {
                    return nil
                }

                let appName = FileManager.default
                    .displayName(atPath: url.path)
                    .replacingOccurrences(of: ".app", with: "")

                return AppItem(
                    name: appName,
                    bundleIdentifier: bundleIdentifier,
                    path: url
                )
            }
        } catch {
            print("Scan failed for \(directory.path): \(error)")
            return []
        }
    }
}
