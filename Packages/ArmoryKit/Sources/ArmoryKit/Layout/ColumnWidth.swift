/// How wide a resizable side column may be.
public enum ColumnWidth {
    /// Keeps `proposed` between `min` and `max`, and leaves the other column at least `otherMin` of `total`.
    /// Never goes below `min`.
    public static func clamp(_ proposed: Double, min lower: Double, max upper: Double, total: Double, otherMin: Double) -> Double {
        let ceiling = Swift.max(lower, Swift.min(upper, total - otherMin))
        return Swift.min(Swift.max(proposed, lower), ceiling)
    }
}
