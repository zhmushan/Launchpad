//
//  SearchResultsView.swift
//  Launchpad
//

import SwiftUI

struct SearchResultsView: View {
    let items: [LaunchpadItem]
    let gridLayout: GridLayoutViewModel
    let onAppTap: (AppItem) -> Void

    var body: some View {
        ScrollView {
            if items.isEmpty {
                emptyResultsView
            } else {
                resultsGrid
            }
        }
    }

    private var emptyResultsView: some View {
        VStack(spacing: 16) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 48))
                .foregroundColor(.white.opacity(0.5))

            Text("No Results")
                .font(.system(size: 18, weight: .medium))
                .foregroundColor(.white.opacity(0.7))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.top, 100)
    }

    private var resultsGrid: some View {
        LazyVGrid(columns: gridLayout.columns, spacing: gridLayout.verticalSpacing) {
            ForEach(items) { item in
                if case .app(let app) = item {
                    AppIconView(
                        app: app,
                        iconSize: gridLayout.iconSize,
                        onTap: { onAppTap(app) }
                    )
                    .frame(width: gridLayout.itemSize.width, height: gridLayout.itemSize.height)
                }
            }
        }
        .padding(.horizontal, 80)
        .padding(.vertical, 40)
    }
}
