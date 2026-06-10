import Foundation

extension Array where Element: Hashable {
    /// Returns the array with duplicate elements removed, keeping the first
    /// occurrence of each element and preserving the original order.
    public func deduplicatedPreservingOrder() -> [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}
