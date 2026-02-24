//
//  AppDelegate.swift
//  Launchpad
//

import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var windowController: WindowController?
    private let viewModel = LaunchpadViewModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)

        windowController = WindowController(viewModel: viewModel)
        windowController?.showWindow()

        HotKeyService.shared.register { [weak self] in
            self?.toggleLaunchpad()
        }

        Task {
            await viewModel.loadApplications()
        }
    }

    private func toggleLaunchpad() {
        if viewModel.isVisible {
            windowController?.hideWindow()
        } else {
            windowController?.showWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        guard !flag else { return true }
        if !viewModel.isVisible {
            windowController?.showWindow()
        }
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        if !viewModel.isVisible {
            windowController?.showWindow()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        HotKeyService.shared.unregister()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
}
