//
//  AppIconView.swift
//  Launchpad
//

import AppKit
import SwiftUI

struct AppIconView: View {
    let app: AppItem
    let iconSize: CGFloat
    let onTap: () -> Void

    @State private var isPressed = false
    @State private var icon: NSImage?

    var body: some View {
        VStack(spacing: 8) {
            Group {
                if let icon = icon {
                    Image(nsImage: icon)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.gray.opacity(0.3))
                }
            }
            .frame(width: iconSize, height: iconSize)
            .scaleEffect(isPressed ? AnimationConstants.iconScale : 1.0)
            .animation(AnimationConstants.iconPress, value: isPressed)

            Text(app.name)
                .font(.system(size: 12))
                .foregroundColor(.white)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: iconSize + 20)
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(AnimationConstants.iconPress) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isPressed = false
                onTap()
            }
        }
        .task {
            icon = await IconCacheService.shared.icon(for: app, size: iconSize)
        }
    }
}
