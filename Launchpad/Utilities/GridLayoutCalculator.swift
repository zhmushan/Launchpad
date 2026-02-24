//
//  GridLayoutCalculator.swift
//  Launchpad
//

import Foundation

struct GridLayoutCalculator {
    let screenSize: CGSize
    let columns: Int
    let rows: Int

    var itemSize: CGSize {
        let horizontalPadding: CGFloat = 100
        let verticalPadding: CGFloat = 120
        let horizontalSpacing: CGFloat = 20
        let verticalSpacing: CGFloat = 30

        let availableWidth = screenSize.width - (horizontalPadding * 2)
        let availableHeight = screenSize.height - (verticalPadding * 2)

        let itemWidth = (availableWidth - CGFloat(columns - 1) * horizontalSpacing) / CGFloat(columns)
        let itemHeight = (availableHeight - CGFloat(rows - 1) * verticalSpacing) / CGFloat(rows)

        return CGSize(width: min(itemWidth, 120), height: min(itemHeight, 140))
    }

    var iconSize: CGFloat {
        min(itemSize.width * 0.7, 80)
    }

    var horizontalSpacing: CGFloat {
        20
    }

    var verticalSpacing: CGFloat {
        30
    }

    var gridPadding: EdgeInsets {
        EdgeInsets(top: 80, leading: 80, bottom: 80, trailing: 80)
    }

    func indexToPosition(_ index: Int) -> (row: Int, column: Int) {
        (row: index / columns, column: index % columns)
    }

    func positionToIndex(row: Int, column: Int) -> Int {
        row * columns + column
    }
}

struct EdgeInsets {
    let top: CGFloat
    let leading: CGFloat
    let bottom: CGFloat
    let trailing: CGFloat
}
