//
//  GridLayoutViewModel.swift
//  Launchpad
//

import Foundation
import Observation
import SwiftUI

@Observable
@MainActor
final class GridLayoutViewModel {
    var screenSize: CGSize = .zero
    var calculator: GridLayoutCalculator?

    func updateScreenSize(_ size: CGSize) {
        screenSize = size
        calculator = GridLayoutCalculator(
            screenSize: size,
            columns: GridConstants.columns,
            rows: GridConstants.rows
        )
    }

    var itemSize: CGSize {
        calculator?.itemSize ?? CGSize(width: 100, height: 120)
    }

    var iconSize: CGFloat {
        calculator?.iconSize ?? 64
    }

    var horizontalSpacing: CGFloat {
        calculator?.horizontalSpacing ?? 20
    }

    var verticalSpacing: CGFloat {
        calculator?.verticalSpacing ?? 30
    }

    var columns: [GridItem] {
        Array(repeating: GridItem(.fixed(itemSize.width), spacing: horizontalSpacing), count: GridConstants.columns)
    }

    func indexFromLocation(_ location: CGPoint, in containerSize: CGSize) -> Int? {
        let padding: CGFloat = 80
        let adjustedX = location.x - padding
        let adjustedY = location.y - padding

        guard adjustedX >= 0 && adjustedY >= 0 else { return nil }

        let column = Int(adjustedX / (itemSize.width + horizontalSpacing))
        let row = Int(adjustedY / (itemSize.height + verticalSpacing))

        guard column >= 0 && column < GridConstants.columns,
              row >= 0 && row < GridConstants.rows else { return nil }

        return row * GridConstants.columns + column
    }
}
