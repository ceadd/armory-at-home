import SwiftUI

/// A thin capsule showing stock against a target.
struct StockBar: View {
    let fraction: Double
    let color: Color
    var height: CGFloat = 8

    var body: some View {
        Capsule()
            .fill(.quaternary)
            .overlay(alignment: .leading) {
                GeometryReader { geo in
                    Capsule().fill(color).frame(width: max(geo.size.width * fraction, fraction > 0 ? height : 0))
                }
            }
            .frame(height: height)
            .accessibilityHidden(true)
    }
}
