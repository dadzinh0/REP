import SwiftUI

enum REPDesign {
    static let canvas = Color(uiColor: .systemBackground)
    static let field = Color(uiColor: .secondarySystemBackground)
    static let text = Color(uiColor: .label)
    static let secondaryText = Color(uiColor: .secondaryLabel)
    static let inset: CGFloat = 16
    static let gap: CGFloat = 8
    static let radius: CGFloat = 8
    static let touch: CGFloat = 44
    static let number: Font = .body.weight(.medium).monospacedDigit()
    static func tabDuration(reduceMotion: Bool) -> Double { reduceMotion ? 0 : 0.18 }
    static let sectionGap: CGFloat = 20
    static let rule = Color(uiColor: .separator).opacity(0.55)
    static func launchDuration(reduceMotion: Bool, restoring: Bool) -> Double { reduceMotion || restoring ? 0 : 0.9 }
}

struct REPQuietActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.frame(minHeight: REPDesign.touch)
            .contentShape(Rectangle()).opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// Keep the user's raw text while editing. A Double-formatted TextField can
/// restore its previous digit when a live-saved value is temporarily empty.
/// The negative draft marker is rejected by each form's existing validation;
/// it is never written to the workout store or training preferences.
struct REPDecimalField: View {
    let title: String
    @Binding var value: Double
    let focus: FocusState<Bool>.Binding
    @State private var text: String
    @State private var lastValid: Double

    init(_ title: String, value: Binding<Double>, focus: FocusState<Bool>.Binding) {
        self.title = title; _value = value; self.focus = focus
        _text = State(initialValue: Self.display(value.wrappedValue))
        _lastValid = State(initialValue: value.wrappedValue.isFinite && value.wrappedValue >= 0 ? value.wrappedValue : 0)
    }
    private static func display(_ value: Double) -> String {
        value.formatted(.number.grouping(.never).precision(.fractionLength(0...3)))
    }
    var body: some View {
        TextField(title, text: Binding(get: { text }, set: { raw in
            text = raw
            if let parsed = REPNumber.parse(raw), parsed >= 0 {
                lastValid = parsed; value = parsed
            } else { value = -1 }
        }))
        .keyboardType(.decimalPad).focused(focus).frame(minHeight: 44)
        .onChange(of: value) { _, number in
            // SwiftUI can deliver an earlier value after the next keystroke.
            // While focused, the raw text owns the draft, including a trailing
            // decimal separator. Reconcile external changes when not editing.
            if !focus.wrappedValue, number.isFinite, number >= 0, REPNumber.parse(text) != number {
                text = Self.display(number); lastValid = number
            }
        }
        .onChange(of: focus.wrappedValue) { _, editing in
            if !editing {
                if !value.isFinite || value < 0 { value = lastValid }
                text = Self.display(value)
            }
        }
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
    @State private var logoOpacity = 0.0
    @State private var opacity = 1.0
    var body: some View {
        Group {
            if visible && !restoring && !reduceMotion {
                ZStack {
                    Color.black.ignoresSafeArea()
                    Image("REPLogo").resizable().scaledToFit().frame(width: 112, height: 112)
                        .opacity(logoOpacity)
                }
                .opacity(opacity).allowsHitTesting(false).accessibilityHidden(true)
            }
        }
        .task {
            guard !restoring, !reduceMotion else { visible = false; return }
            withAnimation(.easeOut(duration: 0.2)) { logoOpacity = 1 }
            do {
                try await Task.sleep(for: .milliseconds(550))
                withAnimation(.easeInOut(duration: 0.35)) { opacity = 0 }
                try await Task.sleep(for: .milliseconds(350))
                visible = false
            } catch { visible = false }
        }
    }
}
