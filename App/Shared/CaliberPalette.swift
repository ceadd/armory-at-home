import SwiftUI

/// Colors for caliber dots and bars. Readable in light and dark mode.
enum CaliberPalette {
    static let colors: [Color] = [.blue, .purple, .teal, .indigo, .orange, .pink, .green, .brown]
    static let names = ["Blue", "Purple", "Teal", "Indigo", "Orange", "Pink", "Green", "Brown"]

    static func color(_ index: Int) -> Color { colors[((index % colors.count) + colors.count) % colors.count] }
}
