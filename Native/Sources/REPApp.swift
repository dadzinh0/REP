import SwiftUI

enum REPSection: Hashable {
    case workout, program, history
}

enum REPBrand {
    static let red = Color(red: 237.0 / 255, green: 37.0 / 255, blue: 43.0 / 255)
}

@main
struct REPApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var store = REPStore()

    private var colorScheme: ColorScheme? {
        switch store.backup.preferences.theme {
        case "light": .light
        case "dark": .dark
        default: nil
        }
    }

    var body: some Scene {
        WindowGroup {
            if let diagnostic = store.recoveryDiagnostic {
                REPSaveRecoveryView(rawData: store.recoveryData, diagnostic: diagnostic)
            } else {
            TabView(selection: $store.selectedSection) {
                NavigationStack {
                    REPWorkoutView(store: store).modifier(REPTabFade(selection: store.selectedSection, section: .workout))
                }
                    .tabItem { Label("Workout", systemImage: "dumbbell") }.tag(REPSection.workout)
                NavigationStack {
                    REPProgramView(store: store).modifier(REPTabFade(selection: store.selectedSection, section: .program))
                }
                    .tabItem { Label("Program", systemImage: "list.clipboard") }.tag(REPSection.program)
                NavigationStack {
                    REPHistoryView(store: store).modifier(REPTabFade(selection: store.selectedSection, section: .history))
                }
                    .tabItem { Label("History", systemImage: "clock.arrow.circlepath") }.tag(REPSection.history)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { store.flushPendingSave() }
            }
            .tint(REPBrand.red)
            .preferredColorScheme(colorScheme)
            .overlay { REPLaunchOverlay(restoring: store.activeWorkout != nil) }
            .alert("REP", isPresented: Binding(
                get: { store.errorMessage != nil },
                set: { if !$0 { store.errorMessage = nil } }
            )) {
                Button("OK", role: .cancel) { store.errorMessage = nil }
            } message: {
                Text(store.errorMessage ?? "")
            }
            }
        }
    }
}

struct REPThemeMenu: View {
    @ObservedObject var store: REPStore

    var body: some View {
        Menu {
            Button { store.setTheme("system") } label: {
                Label("System", systemImage: "circle.lefthalf.filled")
            }
            Button { store.setTheme("light") } label: {
                Label("Light", systemImage: "sun.max")
            }
            Button { store.setTheme("dark") } label: {
                Label("Dark", systemImage: "moon")
            }
        } label: {
            Image(systemName: store.backup.preferences.theme == "dark" ? "moon" : "sun.max")
        }
        .accessibilityLabel("Appearance")
    }
}

struct REPEmptyState: View {
    let title: String
    let detail: String

    var body: some View {
        ContentUnavailableView(title, systemImage: "dumbbell", description: Text(detail))
            .padding(.vertical, 28)
    }
}

func repDate(_ milliseconds: Double, style: Date.FormatStyle = .dateTime.weekday(.abbreviated).month(.abbreviated).day()) -> String {
    Date(timeIntervalSince1970: milliseconds / 1000).formatted(style)
}
