import SwiftUI
import SwiftData

// MARK: - Alta de ejercicio

/// Pantalla «NUEVO EJERCICIO», rehecha desde cero. El nombre lo propone la app
/// a partir de las opciones elegidas; el usuario puede cambiarlo.
///
/// Guarda el ejercicio en `Exercise` y, si hay patrón o agarre, su fila en
/// `ExerciseOptions`. Sin pruebas ni compilación verificadas en este entorno.
public struct AddExerciseView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Exercise.name) private var existingExercises: [Exercise]

    /// Muestra el pop-up de nombre generado solo una vez por instalación.
    @AppStorage("exerciseNameHintSeen") private var nameHintSeen: Bool = false

    @State private var pattern: ExercisePattern?
    @State private var grip: ExerciseGrip?
    @State private var gripWidth: ExerciseGripWidth?
    @State private var muscleGroup: MuscleGroup = .chest
    @State private var equipmentType: EquipmentType = .dumbbell
    @State private var isCompound: Bool = true
    @State private var requiresStraps = false
    @State private var targetRepsMin = 6
    @State private var targetRepsMax = 8
    @State private var restSeconds = 90

    /// Nombre que se muestra y se guarda. Empieza con la sugerencia y deja de
    /// seguirla en cuanto el usuario lo escribe a mano.
    @State private var name: String = ""
    @State private var nameIsManual: Bool = false
    @State private var showingNameHint = false
    @State private var showingDuplicateChoice = false
    @State private var saveErrorMessage: String?

    @FocusState private var nameFocused: Bool

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                TechnicalGridBackground()

                Form {
                    Section {
                        nameRow
                    } header: {
                        sectionHeader("Nombre")
                    } footer: {
                        Text(nameFooter)
                    }

                    Section {
                        Picker("Grupo muscular", selection: $muscleGroup) {
                            ForEach(MuscleGroup.primarySelectionCases) { group in
                                Text(group.rawValue).tag(group)
                            }
                        }
                        Picker("Equipamiento", selection: $equipmentType) {
                            ForEach(EquipmentType.allCases) { equipment in
                                Text(equipment.rawValue).tag(equipment)
                            }
                        }
                    } header: {
                        sectionHeader("Definición")
                    }

                    executionSection

                    Section {
                        Stepper("Mínimo: \(targetRepsMin)", value: $targetRepsMin, in: 1...50)
                            .onChange(of: targetRepsMin) { _, newValue in
                                if newValue > targetRepsMax { targetRepsMax = newValue }
                            }
                        Stepper("Máximo: \(targetRepsMax)", value: $targetRepsMax, in: 1...50)
                            .onChange(of: targetRepsMax) { _, newValue in
                                if newValue < targetRepsMin { targetRepsMin = newValue }
                            }
                        Stepper("Descanso: \(restSeconds) s", value: $restSeconds, in: 30...300, step: 15)
                    } header: {
                        sectionHeader("Repeticiones y descanso")
                    }
                }
                .scrollContentBackground(.hidden)
            }
            .preferredColorScheme(.dark)
            .tint(EndfieldPalette.accentYellow)
            .navigationTitle("NUEVO EJERCICIO")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar") { requestSave() }
                        .fontWeight(.bold)
                        .disabled(trimmedName.isEmpty)
                }
            }
            .onChange(of: pattern) { _, _ in refreshSuggestedName() }
            .onChange(of: grip) { _, newValue in
                if newValue == nil { gripWidth = nil }
                refreshSuggestedName()
            }
            .onChange(of: gripWidth) { _, _ in refreshSuggestedName() }
            .onChange(of: equipmentType) { _, _ in refreshSuggestedName() }
            .onChange(of: isCompound) { _, newValue in applyDefaultTargetReps(for: newValue) }
            .onChange(of: nameFocused) { _, focused in
                if focused && !nameHintSeen {
                    nameHintSeen = true
                    showingNameHint = true
                }
            }
            .alert("Nombre generado por AppGym", isPresented: $showingNameHint) {
                Button("Entendido", role: .cancel) {}
            } message: {
                Text("AppGym creará el nombre a partir de lo que elijas en las preguntas de esta pantalla. Te recomendamos no escribirlo tú: así es más fácil detectar ejercicios repetidos. Podrás cambiarlo al final.")
            }
            .confirmationDialog(
                "Ya existe un ejercicio con este nombre",
                isPresented: $showingDuplicateChoice,
                titleVisibility: .visible
            ) {
                Button("Usar el existente") { dismiss() }
                Button("Crear igualmente") { save() }
                Button("Cambiar nombre") { nameFocused = true }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("Hay un ejercicio llamado «\(trimmedName)». ¿Qué quieres hacer?")
            }
            .alert(
                "No se pudo guardar",
                isPresented: Binding(
                    get: { saveErrorMessage != nil },
                    set: { if !$0 { saveErrorMessage = nil } }
                )
            ) {
                Button("Entendido", role: .cancel) { saveErrorMessage = nil }
            } message: {
                Text(saveErrorMessage ?? "")
            }
        }
    }

    // MARK: - Secciones

    private var nameRow: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            TextField("Nombre del ejercicio", text: $name)
                .focused($nameFocused)
                .onChange(of: name) { _, newValue in
                    // Si el usuario escribe, el nombre deja de seguir la sugerencia.
                    if newValue != suggestedName {
                        nameIsManual = true
                    }
                }
                .accessibilityLabel("Nombre del ejercicio")

            if let match = matchingExistingName {
                Text("Ya existe «\(match)».")
                    .font(.footnote)
                    .foregroundStyle(EndfieldPalette.accentRed)
            }
        }
    }

    private var executionSection: some View {
        Section {
            Picker("Patrón de movimiento", selection: $pattern) {
                Text("Sin elegir").tag(ExercisePattern?.none)
                ForEach(ExercisePattern.allCases) { option in
                    Text(option.label).tag(ExercisePattern?.some(option))
                }
            }

            Picker("Tipo", selection: $isCompound) {
                Text("Complejo").tag(true)
                Text("Aislamiento").tag(false)
            }
            .pickerStyle(.segmented)

            if gripApplies {
                Picker("Agarre", selection: $grip) {
                    Text("Sin agarre").tag(ExerciseGrip?.none)
                    ForEach(ExerciseGrip.allCases) { option in
                        Text(option.label).tag(ExerciseGrip?.some(option))
                    }
                }

                if grip != nil {
                    Picker("Ancho", selection: $gripWidth) {
                        Text("Sin ancho").tag(ExerciseGripWidth?.none)
                        ForEach(ExerciseGripWidth.allCases) { option in
                            Text(option.label).tag(ExerciseGripWidth?.some(option))
                        }
                    }
                }
            }

            Toggle("Requiere straps", isOn: $requiresStraps)
        } header: {
            sectionHeader("EJE.03 · Ejecución")
        }
    }

    private func sectionHeader(_ text: String) -> some View {
        Text(text.uppercased())
            .font(EndfieldFont.label(9.0))
            .tracking(1.0)
            .foregroundStyle(EndfieldPalette.textSecondary)
    }

    // MARK: - Nombre

    /// El agarre solo tiene sentido en patrones de tracción, empuje o curl.
    private var gripApplies: Bool {
        guard let pattern else { return false }
        return [.press, .jalon, .remo, .curl].contains(pattern)
    }

    private var suggestedName: String {
        let options = ExerciseNameOptions(
            pattern: pattern,
            grip: grip,
            gripWidth: gripWidth,
            equipmentLabel: equipmentType.rawValue
        )
        return ExerciseNameGenerator.suggestedName(for: options) ?? ""
    }

    private func refreshSuggestedName() {
        if !nameIsManual {
            name = suggestedName
        }
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingExistingName: String? {
        let names = existingExercises.map { $0.name }
        guard ExerciseNameGenerator.isDuplicate(trimmedName, amongExisting: names) else { return nil }
        return names.first { ExerciseNameGenerator.duplicateKey(for: $0) == ExerciseNameGenerator.duplicateKey(for: trimmedName) }
    }

    private var nameFooter: String {
        "Generado a partir de las opciones de abajo. Puedes cambiarlo."
    }

    // MARK: - Guardado

    private func requestSave() {
        guard !trimmedName.isEmpty else { return }
        if matchingExistingName != nil {
            showingDuplicateChoice = true
        } else {
            save()
        }
    }

    private func save() {
        let restCondition: RestCondition = .timer(seconds: restSeconds)
        let newExercise = Exercise(
            name: trimmedName,
            muscleGroup: muscleGroup,
            equipmentType: equipmentType,
            requiresStraps: requiresStraps,
            targetRepsMin: targetRepsMin,
            targetRepsMax: targetRepsMax,
            defaultRestCondition: restCondition,
            isCompound: isCompound,
            primaryMuscles: [muscleGroup]
        )
        newExercise.hasCustomEquipment = true
        newExercise.hasCustomRestCondition = true
        if requiresStraps {
            newExercise.hasCustomRequiresStraps = true
        } else {
            let info: ResolvedExerciseInfo = ExerciseKnowledgeService.resolvedInfo(for: newExercise)
            newExercise.requiresStraps = info.requiresStraps
            newExercise.secondaryMuscles = info.secondaryMuscles
        }
        modelContext.insert(newExercise)

        // Solo se guarda fila de opciones si el usuario eligió algo.
        if pattern != nil || grip != nil {
            let options = ExerciseOptions(
                exerciseID: newExercise.id,
                patternRaw: pattern?.rawValue,
                gripRaw: grip?.rawValue,
                gripWidthRaw: gripWidth?.rawValue
            )
            modelContext.insert(options)
        }

        // Si falla, se retira lo insertado y la hoja sigue abierta con los datos.
        guard PersistenceService.saveOrRollback(modelContext, operation: "guardar el ejercicio") else {
            saveErrorMessage = "No se ha podido crear el ejercicio. Tus datos siguen en el formulario: vuelve a pulsar Guardar."
            return
        }
        dismiss()
    }

    /// Mantiene la regla global 6-8 / 8-10 mientras el usuario no haya
    /// personalizado el rango de repeticiones.
    private func applyDefaultTargetReps(for isCompound: Bool) {
        let isDefaultRange: Bool = (targetRepsMin == 6 && targetRepsMax == 8)
            || (targetRepsMin == 8 && targetRepsMax == 10)
        guard isDefaultRange else { return }

        let range: (min: Int, max: Int) = Exercise.defaultTargetReps(for: isCompound)
        targetRepsMin = range.min
        targetRepsMax = range.max
    }
}
