import AppKit
import ArmoryKit
import SwiftUI

/// Two columns with a divider you can drag. The side column's width is remembered and stays inside
/// limits that always leave the other column usable, so it never jumps back.
struct ResizableColumns<Leading: View, Trailing: View>: View {
    enum Side { case leading, trailing }

    private let side: Side
    private let minWidth: Double
    private let maxWidth: Double
    private let otherMin: Double
    private let leading: Leading
    private let trailing: Trailing
    @AppStorage private var storedWidth: Double
    @State private var dragStart: Double?
    /// The width while dragging; saved to `storedWidth` when the drag ends.
    @State private var liveWidth: Double?

    /// - Parameter side: which column has the adjustable width; the other takes the rest.
    init(key: String, side: Side = .leading, ideal: Double, min: Double, max: Double, otherMin: Double,
         @ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.side = side
        minWidth = min
        maxWidth = max
        self.otherMin = otherMin
        self.leading = leading()
        self.trailing = trailing()
        _storedWidth = AppStorage(wrappedValue: ideal, "columnWidth.\(key)")
    }

    var body: some View {
        GeometryReader { geo in
            let width = clamped(liveWidth ?? storedWidth, total: geo.size.width)
            HStack(spacing: 0) {
                if side == .leading {
                    leading.frame(width: width).frame(maxHeight: .infinity)
                    handle(width: width, total: geo.size.width)
                    trailing.frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    leading.frame(maxWidth: .infinity, maxHeight: .infinity)
                    handle(width: width, total: geo.size.width)
                    trailing.frame(width: width).frame(maxHeight: .infinity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }

    private func clamped(_ proposed: Double, total: Double) -> Double {
        ColumnWidth.clamp(proposed, min: minWidth, max: maxWidth, total: total - 1, otherMin: otherMin)
    }

    private func handle(width: Double, total: Double) -> some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(width: 1)
            .overlay {
                // A wider invisible strip makes the line easy to grab.
                Color.clear
                    .frame(width: 9)
                    .contentShape(Rectangle())
                    .pointerStyle(.columnResize)
                    .gesture(
                        DragGesture(minimumDistance: 1, coordinateSpace: .global)
                            .onChanged { value in
                                let start = dragStart ?? width
                                dragStart = start
                                let moved = side == .leading ? value.translation.width : -value.translation.width
                                liveWidth = clamped(start + moved, total: total)
                            }
                            .onEnded { _ in
                                if let liveWidth { storedWidth = liveWidth }
                                liveWidth = nil
                                dragStart = nil
                            }
                    )
                    .accessibilityElement()
                    .accessibilityLabel("Column divider")
                    .accessibilityValue("\(Int(width)) points")
                    .accessibilityAdjustableAction { direction in
                        let step: Double = direction == .increment ? 20 : -20
                        storedWidth = clamped(width + step, total: total)
                    }
            }
            .zIndex(1)
    }
}
