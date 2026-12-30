import SwiftUI

/// A key to press, the same wherever one is shown: a square, or as wide as its word needs, such as Space.
struct KeyCap: View {
    var key: String
    init(_ key: String) { self.key = key }
    static let side: CGFloat = 20
    var body: some View {
        let isWord = key.count > 1, shape = RoundedRectangle(cornerRadius: 5, style: .continuous)
        Text(key).font(isWord ? .system(size: 11, weight: .semibold) : .system(size: 12, weight: .semibold)).lineLimit(1).fixedSize()
            .padding(.horizontal, isWord ? 7 : 0).frame(minWidth: Self.side).frame(height: Self.side)
            .background(shape.fill(.primary.opacity(0.10))).overlay(shape.strokeBorder(.primary.opacity(0.18), lineWidth: 0.5))
    }
}
