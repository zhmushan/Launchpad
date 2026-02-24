//
//  AnimationConstants.swift
//  Launchpad
//

import SwiftUI

enum AnimationConstants {
    static let launchpadShowDuration: TimeInterval = 0.3
    static let launchpadHideDuration: TimeInterval = 0.22

    static let showAnimation: Animation = .timingCurve(
        0.16,
        0.84,
        0.22,
        1.0,
        duration: launchpadShowDuration
    )
    static let hideAnimation: Animation = .timingCurve(
        0.4,
        0.0,
        1.0,
        1.0,
        duration: launchpadHideDuration
    )
    static let pageTransition: Animation = .spring(response: 0.35, dampingFraction: 0.85)
    static let iconPress: Animation = .spring(response: 0.2, dampingFraction: 0.6)
    static let folderOpen: Animation = .spring(response: 0.35, dampingFraction: 0.8)
    static let folderClose: Animation = .easeOut(duration: 0.2)
    static let dragAnimation: Animation = .spring(response: 0.3, dampingFraction: 0.7)
    static let searchAnimation: Animation = .easeInOut(duration: 0.2)

    static let iconScale: CGFloat = 0.9
    static let folderPreviewScale: CGFloat = 0.85
}
