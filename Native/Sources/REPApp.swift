import SwiftUI

@main
struct REPApp: App {
    var body: some Scene {
        WindowGroup {
            PipelineCheckView()
        }
    }
}

private struct PipelineCheckView: View {
    @State private var taps = 0
    private let repRed = Color(red: 237.0 / 255, green: 37.0 / 255, blue: 43.0 / 255)

    var body: some View {
        VStack(spacing: 24) {
            Text("REP")
                .font(.system(size: 48, weight: .black, design: .rounded))
                .foregroundStyle(repRed)
            Text("Native iOS build check")
                .font(.title2.weight(.semibold))
            Text("SwiftUI · iOS 18 · ARM64")
                .foregroundStyle(.secondary)
            Button("Tap to verify · \(taps)") { taps += 1 }
                .buttonStyle(.borderedProminent)
                .tint(repRed)
        }
        .padding(32)
    }
}
