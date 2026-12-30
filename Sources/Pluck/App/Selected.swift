import SwiftUI

/// Something as it looks while it is selected on the screen, for pictures: with the numbers of the real selection, so that the two
/// can't drift apart. Like the screen, what lies around it has to be a little darker: `InkView.dimness`.
struct Selected<Content: View>: View {
    var room = CGSize.zero
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: InkView.radius)
        content.padding(.horizontal, room.width).padding(.vertical, room.height)
            .background { shape.fill(Color(nsColor: Ink.paper)).shadow(color: .black.opacity(Rim.shadow.strength), radius: Rim.shadow.blur / 2, y: Rim.shadow.drop) }
            // Over the words, as on the screen.
            .overlay(shape.fill(.white.opacity(InkView.wash)).allowsHitTesting(false))
            .overlay(shape.strokeBorder(.white.opacity(Rim.line), lineWidth: 1).allowsHitTesting(false))
            .overlay(CropMarks(.medium).foregroundStyle(.white))
    }
}
