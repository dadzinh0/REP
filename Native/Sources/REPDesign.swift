import SwiftUI

enum REPDesign {
    static let canvas = Color(uiColor: .systemBackground)
    static let field = Color(uiColor: .secondarySystemBackground)
    static let text = Color(uiColor: .label)
    static let secondaryText = Color(uiColor: .secondaryLabel)
    static let inset: CGFloat = 16
    static let gap: CGFloat = 8
    static let radius: CGFloat = 10
    static let touch: CGFloat = 44
    static let number: Font = .body.weight(.medium).monospacedDigit()
    static func tabDuration(reduceMotion: Bool) -> Double { reduceMotion ? 0 : 0.18 }
    static func launchDuration(reduceMotion: Bool, restoring: Bool) -> Double { reduceMotion || restoring ? 0 : 0.55 }
}

struct REPQuietActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minHeight: REPDesign.touch)
            .contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

struct REPScreenStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .scrollContentBackground(.hidden)
            .listRowBackground(REPDesign.canvas)
            .background(REPDesign.canvas)
    }
}

/// Each native tab keeps its own navigation tree. Only the selected content's
/// opacity changes; selection never rebuilds the store or touches rest deadlines.
struct REPTabFade: ViewModifier {
    let selection: REPSection
    let section: REPSection
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opacity = 1.0
    func body(content: Content) -> some View {
        content.opacity(opacity)
            .task(id: selection) {
                guard selection == section, !reduceMotion else { opacity = 1; return }
                opacity = 0.92
                await Task.yield()
                withAnimation(.easeOut(duration: REPDesign.tabDuration(reduceMotion: reduceMotion))) { opacity = 1 }
            }
    }
}

struct REPLaunchOverlay: View {
    let restoring: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = true
    @State private var opacity = 1.0
    var body: some View {
        Group {
            if visible && !restoring && !reduceMotion {
                ZStack {
                    Color.black.ignoresSafeArea()
                    Image("REPLogo").resizable().scaledToFit().frame(width: 112, height: 112)
                        .offset(y: opacity == 1 ? 0 : -4)
                }
                .opacity(opacity).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .task {
            guard !restoring, !reduceMotion else { visible = false; return }
            withAnimation(.easeOut(duration: REPDesign.launchDuration(reduceMotion: reduceMotion, restoring: restoring))) {
                opacity = 0
            } completion: { visible = false }
        }
    }
}
