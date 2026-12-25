import SwiftUI
import UniformTypeIdentifiers

struct REPProgramView: View {
    @ObservedObject var store: REPStore
    @State private var notesExercise: REPExercise?
    @State private var showTrainingOptions = false
    @State private var showProgramEditor = false
    @State private var showRenameProgram = false
    @State private var showProgramImport = false
    @State private var dayEditor: DayEditorContext?
    @State private var exerciseEditor: ExerciseEditorContext?
    @State private var exporting = false
    @State private var restoring = false
    @State private var exportDocument = REPBackupDocument(data: Data())
    @State private var pendingRestore: REPBackup?
    @State private var deleteProgramConfirmation = false

    private var program: REPProgram? { store.activeProgram }

    var body: some View {
        List {
            Group {
                if let program {
                    Menu {
                        ForEach(store.backup.programs) { item in
                            Button {
                                store.selectProgram(item.id)
                            } label: {
                                if item.id == program.id { Label(item.name, systemImage: "checkmark") }
                                else { Text(item.name) }
                            }
                        }
                        Divider()
                        Button { showRenameProgram = true } label: { Label("Rename program", systemImage: "pencil") }
                    } label: {
                        HStack(spacing: 7) {
                            Text(program.name).font(.title2.bold()).foregroundStyle(REPDesign.text)
                            Image(systemName: "chevron.down").font(.caption.weight(.bold)).foregroundStyle(REPBrand.red)
                        }
                    }
                    .accessibilityLabel("Select program, current program \(program.name)")

                    HStack(spacing: 10) {
                        Button { showProgramEditor = true } label: { Label("New program", systemImage: "plus").frame(minHeight: 44) }
                        Menu {
                            Button { showTrainingOptions = true } label: { Label("Training options", systemImage: "slider.horizontal.3") }
                            Button { showProgramImport = true } label: { Label("Import plain text", systemImage: "text.alignleft") }
                            Button { beginExport() } label: { Label("Export backup", systemImage: "square.and.arrow.up") }
                            Button { restoring = true } label: { Label("Restore backup", systemImage: "square.and.arrow.down") }
                            if store.backup.programs.count > 1 {
                                Button(role: .destructive) { deleteProgramConfirmation = true } label: { Label("Delete this program", systemImage: "trash") }
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle").font(.title3)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel("Program and backup actions")
                    }
                    .buttonStyle(REPQuietActionStyle())
                    .foregroundStyle(REPDesign.text)
                    .tint(REPBrand.red)

                    Button { showTrainingOptions = true } label: { Label("Training options", systemImage: "slider.horizontal.3").foregroundStyle(REPDesign.text).frame(minHeight: 44) }
                        .accessibilityIdentifier("program.training")
                    ForEach(program.days) { day in
                        dayCard(day, program: program)
                    }

                    Button { dayEditor = DayEditorContext(programID: program.id, day: nil) } label: {
                        Label("Add day", systemImage: "plus")
                            .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 13)
                    }
                    .buttonStyle(REPQuietActionStyle()).foregroundStyle(REPDesign.text)
                } else {
                    REPEmptyState(title: "Create your program", detail: "Add training days and exercises that fit your routine.")
                    Button("Create program") { showProgramEditor = true }
                        .buttonStyle(.borderedProminent).tint(REPBrand.red).frame(maxWidth: .infinity)
                }

                if let error = store.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote).foregroundStyle(.orange)
                }
            }

        }
        .listStyle(.plain)
        .modifier(REPScreenStyle())
        .navigationTitle("Program")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { REPThemeMenu(store: store) } }
        .sheet(item: $notesExercise) { REPExerciseNotesView(store: store, exerciseID: $0.id, name: $0.name, text: store.definition(for: $0.id)?.instructions ?? $0.instructions) }
        .sheet(isPresented: $showTrainingOptions) { REPTrainingSettingsView(store: store) }
        .sheet(isPresented: $showProgramEditor) {
            ProgramNameSheet(title: "New program", initialName: "") { name in
                store.addProgram(name: name, days: [REPDay(name: "Workout A")])
            }
        }
        .sheet(isPresented: $showRenameProgram) {
            if let program {
                ProgramNameSheet(title: "Rename program", initialName: program.name) { name in
                    store.renameProgram(program.id, name: name)
                }
            }
        }
        .sheet(isPresented: $showProgramImport) {
            REPProgramImportSheet { imported in store.importProgram(imported) }
        }
        .sheet(item: $dayEditor) { context in
            DayEditorSheet(store: store, context: context)
        }
        .sheet(item: $exerciseEditor) { context in
            ExerciseEditorSheet(store: store, context: context)
        }
        .fileExporter(isPresented: $exporting, document: exportDocument, contentType: .json, defaultFilename: backupFilename) { result in
            if case let .failure(error) = result { store.errorMessage = "Backup export failed: \(error.localizedDescription)" }
        }
        .fileImporter(isPresented: $restoring, allowedContentTypes: [.json], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                pendingRestore = try REPBackupCodec.decode(Data(contentsOf: url))
            } catch { store.errorMessage = error.localizedDescription }
        }
        .confirmationDialog("Replace all REP data?", isPresented: Binding(
            get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }
        ), titleVisibility: .visible) {
            Button("Replace current data", role: .destructive) {
                if let pendingRestore { store.restore(pendingRestore) }
                pendingRestore = nil
            }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        } message: {
            Text("This backup replaces your programs and history on this iPhone.")
        }
        .confirmationDialog("Delete this program?", isPresented: $deleteProgramConfirmation, titleVisibility: .visible) {
            Button("Delete program", role: .destructive) {
                if let program { store.deleteProgram(program.id) }
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("Completed workouts remain in History.")
        }
    }

    private func dayCard(_ day: REPDay, program: REPProgram) -> some View {
        Section {
            HStack {
                Text(day.name.uppercased()).font(.caption.weight(.bold)).tracking(1)
                Spacer()
                Button { dayEditor = DayEditorContext(programID: program.id, day: day) } label: {
                    Image(systemName: "ellipsis").frame(width: 44, height: 44)
                }
                .buttonStyle(REPQuietActionStyle()).foregroundStyle(.secondary)
                .accessibilityLabel("Edit \(day.name)")
            }
            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                Button("Delete day", role: .destructive) { store.deleteDay(programID: program.id, dayID: day.id) }
            }
            if day.exercises.isEmpty {
                Text("No exercises yet").font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(day.exercises) { exercise in
                    HStack(spacing: 12) {
                    Button {
                        exerciseEditor = ExerciseEditorContext(programID: program.id, dayID: day.id, exercise: exercise)
                    } label: {
                        HStack(alignment: .center) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(exercise.name).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                                Text("\(exercise.sets) × \(exercise.reps) · \(exercise.rest)s rest")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "pencil").font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 5)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(REPQuietActionStyle())
                    .accessibilityIdentifier("program.exercise." + exercise.id)
                    Button { notesExercise = exercise } label: { Text("Notes").frame(minWidth: 44, minHeight: 44) }.font(.caption).foregroundStyle(.secondary).buttonStyle(.borderless).accessibilityIdentifier("program.notes." + exercise.id)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button("Delete", role: .destructive) { store.deleteExercise(exercise.id, programID: program.id, dayID: day.id) }
                    }
                }
            }
            Button {
                exerciseEditor = ExerciseEditorContext(programID: program.id, dayID: day.id, exercise: nil)
            } label: {
                Label("Add exercise", systemImage: "plus").font(.subheadline.weight(.medium))
            }
            .foregroundStyle(REPBrand.red)
        }

    }

    private var backupFilename: String { "rep-backup-\(Date.now.formatted(.iso8601.year().month().day().dateSeparator(.dash)))" }

    private func beginExport() {
        do {
            exportDocument = REPBackupDocument(data: try store.backupData())
            exporting = true
        } catch { store.errorMessage = error.localizedDescription }
    }
}

private struct DayEditorContext: Identifiable {
    var programID: String
    var day: REPDay?
    var id: String { day?.id ?? "new-\(programID)" }
}

private struct ExerciseEditorContext: Identifiable {
    var programID: String
    var dayID: String
    var exercise: REPExercise?
    var id: String { exercise?.id ?? "new-\(dayID)" }
}

private struct ProgramNameSheet: View {
    let title: String
    let initialName: String
    let save: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name: String

    init(title: String, initialName: String, save: @escaping (String) -> Void) {
        self.title = title; self.initialName = initialName; self.save = save
        _name = State(initialValue: initialName)
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Program name", text: $name).textInputAutocapitalization(.words)
            }
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { save(name.trimmingCharacters(in: .whitespacesAndNewlines)); dismiss() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

private struct DayEditorSheet: View {
    @ObservedObject var store: REPStore
    let context: DayEditorContext
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var confirmDelete = false

    init(store: REPStore, context: DayEditorContext) {
        self.store = store; self.context = context
        _name = State(initialValue: context.day?.name ?? "Workout A")
    }

    var body: some View {
        NavigationStack {
            Form {
                TextField("Day name", text: $name).textInputAutocapitalization(.words)
                if context.day != nil {
                    Section {
                        Button("Delete training day", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(context.day == nil ? "Add day" : "Edit day")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        if let day = context.day { store.renameDay(programID: context.programID, dayID: day.id, name: clean) }
                        else { store.addDay(to: context.programID, name: clean) }
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .confirmationDialog("Delete this day?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete day", role: .destructive) {
                    if let day = context.day { store.deleteDay(programID: context.programID, dayID: day.id) }
                    dismiss()
                }
                Button("Cancel", role: .cancel) { }
            } message: { Text("Workouts already in History are kept.") }
        }
        .presentationDetents([.medium])
    }
}

private struct ExerciseEditorSheet: View {
    @ObservedObject var store: REPStore
    let context: ExerciseEditorContext
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var sets: Int
    @State private var reps: String
    @State private var muscle: String
    @State private var rest: Int
    @State private var availableText: String = ""
    @State private var increment: Double
    @State private var loadType: String
    @State private var equipment: REPEquipment
    @State private var customResistance: Bool
    @State private var resistance: Double
    @FocusState private var editing: Bool
    @State private var confirmDelete = false

    init(store: REPStore, context: ExerciseEditorContext) {
        self.store = store; self.context = context
        let exercise = context.exercise
        _name = State(initialValue: exercise?.name ?? "")
        _sets = State(initialValue: exercise?.sets ?? 3)
        _reps = State(initialValue: exercise?.reps ?? "8–12")
        _muscle = State(initialValue: exercise?.muscle ?? "Other")
        _rest = State(initialValue: exercise?.rest ?? 90)
        _availableText = State(initialValue: (exercise?.availableWeights ?? []).map { REPTraining.number($0) }.joined(separator: "; "))
        _increment = State(initialValue: exercise?.increment ?? (exercise?.resolvedEquipment.defaultIncrement ?? 2.5))
        _loadType = State(initialValue: exercise?.loadType ?? "weighted")
        let inferred = exercise?.resolvedEquipment ?? .other
        _equipment = State(initialValue: inferred)
        _customResistance = State(initialValue: exercise?.startingResistance != nil)
        _resistance = State(initialValue: inferred.startingResistance(override: exercise?.startingResistance, barWeight: store.unit == "kg" ? store.backup.preferences.training.barKg : store.backup.preferences.training.barLb))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Exercise name", text: $name).textInputAutocapitalization(.words)
                    Stepper("Working sets · \(sets)", value: $sets, in: 1...30)
                    TextField("Rep range", text: $reps).textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section("Details") {
                    TextField("Muscle group", text: $muscle).textInputAutocapitalization(.words)
                    Stepper("Rest · \(rest) sec", value: $rest, in: 0...900, step: 15)
                    HStack {
                        Text("Weight increase")
                        Spacer()
                        REPDecimalField("2.5", value: $increment, focus: $editing)
                            .keyboardType(.decimalPad).multilineTextAlignment(.trailing).frame(width: 80)
                        Text(store.unit).foregroundStyle(.secondary)
                    }
                    Picker("Load", selection: $loadType) {
                        Text("Weighted").tag("weighted")
                        Text("Bodyweight").tag("bodyweight")
                        Text("Assisted").tag("assisted")
                    }
                }
                Section("Equipment") {
                    TextField("Available weights: 5; 7,5; 10", text: $availableText).focused($editing)
                    Button("Use equipment default increment") { increment = REPTraining.convert(equipment.defaultIncrement, from: "kg", to: store.unit) }
                    REPEquipmentFields(equipment: $equipment, customResistance: $customResistance, resistance: $resistance, unit: store.unit, focus: $editing)
                }
                if context.exercise != nil {
                    Section {
                        Button("Delete exercise", role: .destructive) { confirmDelete = true }
                    }
                }
            }
            .navigationTitle(context.exercise == nil ? "Add exercise" : "Edit exercise")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        var exercise = REPExercise(
                            id: context.exercise?.id ?? UUID().uuidString.lowercased(), name: clean,
                            sets: sets, reps: reps.trimmingCharacters(in: .whitespacesAndNewlines),
                            muscle: muscle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "Other" : muscle,
                            rest: rest, kind: rest >= 150 ? "compound" : "isolation",
                            increment: max(0, increment), loadType: loadType, equipment: equipment,
                            startingResistance: equipment.usesPlates && customResistance ? resistance : nil, instructions: store.definition(for: context.exercise?.id ?? "")?.instructions ?? context.exercise?.instructions ?? ""
                        )
                        exercise.availableWeights = availableText.split(separator: ";").compactMap { REPNumber.parse(String($0).trimmingCharacters(in: .whitespaces)) }
                        store.saveExercise(exercise, programID: context.programID, dayID: context.dayID)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || reps.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !increment.isFinite || increment < 0 || (equipment.usesPlates && customResistance && (!resistance.isFinite || !(0...2000).contains(resistance))))
                    .accessibilityIdentifier("program.exercise.save")
                }
            }
            .toolbar { ToolbarItemGroup(placement: .keyboard) { Spacer(); Button("Done") { editing = false }.accessibilityIdentifier("keyboard.done") } }
            .confirmationDialog("Delete this exercise?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete exercise", role: .destructive) {
                    if let exercise = context.exercise {
                        store.deleteExercise(exercise.id, programID: context.programID, dayID: context.dayID)
                    }
                    dismiss()
                }
                Button("Cancel", role: .cancel) { }
            } message: { Text("Past workout records are kept in History.") }
        }
    }
}

private struct REPProgramImportSheet: View {
    let save: (REPProgram) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var text = "Program: Upper Lower\nDay: Upper\nBench Press | 3 x 6–8 | 150\nRow | 3 x 8–12 | 120\nDay: Lower\nSquat | 3 x 5 | 180"
    @State private var parseError: String?

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 10) {
                Text("One exercise per line. Separate the name, sets × reps and rest seconds with |.")
                    .font(.subheadline).foregroundStyle(.secondary)
                TextEditor(text: $text)
                    .font(.system(.body, design: .monospaced))
                    .padding(8)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityLabel("Training program text")
                if let parseError {
                    Text(parseError).font(.footnote).foregroundStyle(.red)
                }
                Text("Lines starting with Program:, Day: or Workout: set names. Example: Squat | 3 x 5 | 180")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .padding(16)
            .navigationTitle("Import text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") {
                        do { save(try REPProgramTextParser.parse(text)); dismiss() }
                        catch { parseError = error.localizedDescription }
                    }
                }
            }
        }
    }
}

struct REPBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
