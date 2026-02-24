//
//  SearchBarView.swift
//  Launchpad
//

import SwiftUI

struct SearchBarView: View {
    @Binding var searchText: String
    @Binding var isSearching: Bool
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(.white.opacity(0.7))
                .font(.system(size: 14))

            TextField("Search", text: $searchText)
                .textFieldStyle(.plain)
                .foregroundColor(.white)
                .font(.system(size: 14))
                .focused($isFocused)
                .onChange(of: searchText) { _, newValue in
                    if !newValue.isEmpty {
                        isSearching = true
                    }
                }
                .onSubmit {
                    if searchText.isEmpty {
                        isSearching = false
                    }
                }

            if !searchText.isEmpty {
                Button {
                    clearSearch()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.white.opacity(0.7))
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.white.opacity(0.15))
        )
        .frame(width: 240)
        .onChange(of: isSearching) { _, newValue in
            if newValue {
                isFocused = true
            }
        }
    }

    private func clearSearch() {
        searchText = ""
        isFocused = false
        isSearching = false
    }
}
