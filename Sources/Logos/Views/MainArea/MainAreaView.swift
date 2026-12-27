import SwiftUI

struct MainAreaView: View {
    let project: String?

    @Environment(WindowLayoutState.self) private var layout

    var body: some View {
        @Bindable var layout = layout

        GeometryReader { geo in
            VStack(spacing: 0) {
                TopPanesView()
                    // The preview follows the open file. Without this, moving to another project
                    // would look like opening its file again, and build it again.
                    .id(project)
                    .frame(height: geo.size.height * layout.topAreaHeightFraction)

                ResizableDivider(axis: .horizontal) { delta in
                    let newFraction = layout.topAreaHeightFraction + (delta / geo.size.height)
                    layout.topAreaHeightFraction = newFraction
                }

                SessionArea()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}
