//
//  PageIndicatorView.swift
//  Launchpad
//

import SwiftUI

struct PageIndicatorView: View {
    let currentPage: Int
    let totalPages: Int
    let onPageSelect: (Int) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<totalPages, id: \.self) { index in
                Circle()
                    .fill(index == currentPage ? Color.white : Color.white.opacity(0.4))
                    .frame(width: 8, height: 8)
                    .scaleEffect(index == currentPage ? 1.2 : 1.0)
                    .animation(.easeInOut(duration: 0.2), value: currentPage)
                    .onTapGesture {
                        onPageSelect(index)
                    }
            }
        }
        .padding(.vertical, 12)
    }
}
