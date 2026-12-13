import SwiftUI
import UniformTypeIdentifiers

struct REPSaveRecoveryView: View {
    let rawData: Data?
    let diagnostic: String
    @State private var exporting = false
    @State private var exportError: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                Image(systemName: "externaldrive.badge.exclamationmark").font(.largeTitle).foregroundStyle(REPBrand.red)
                Text("Saved data could not be read").font(.title2.bold())
                Text("REP has left the original save untouched. Export a copy before taking any recovery steps.")
                    .foregroundStyle(.secondary)
                Button { exporting = true } label: { Label("Export Original Data", systemImage: "square.and.arrow.up") }
                    .buttonStyle(.borderedProminent).tint(REPBrand.red).disabled(rawData == nil)
                    .accessibilityIdentifier("recovery.export")
                DisclosureGroup("View Diagnostic Error") {
                    ScrollView { Text(diagnostic).font(.system(.footnote, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                        .frame(maxHeight: 260)
                        .accessibilityIdentifier("recovery.diagnostic")
                }.accessibilityIdentifier("recovery.diagnostic.disclosure")
                Spacer()
            }.padding()
            .navigationTitle("REP Recovery").navigationBarTitleDisplayMode(.inline)
            .fileExporter(isPresented: $exporting, document: RawJSONDocument(data: rawData ?? Data()), contentType: .json, defaultFilename: "rep.data.v1.json") { result in
                if case .failure(let error) = result { exportError = error.localizedDescription }
            }
            .alert("Export failed", isPresented: Binding(get: { exportError != nil }, set: { if !$0 { exportError = nil } })) {
                Button("OK", role: .cancel) { exportError = nil }
            } message: { Text(exportError ?? "") }
        }
    }
}

struct RawJSONDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data, .json, .plainText] }
    static var writableContentTypes: [UTType] { [.json] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        return FileWrapper(regularFileWithContents: data)
    }
}
