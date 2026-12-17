import SwiftUI
import SwiftData

// MARK: - Alta de ejercicio

/// Pantalla «NUEVO EJERCICIO». Usa la misma estructura y estilo que la ficha
/// de edición (apartados 01 a 06). El nombre lo propone la app a partir de las
/// opciones elegidas y el usuario puede cambiarlo.
///
/// Sin compilar ni probar en este entorno.
public struct AddExerciseView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Exercise.name) private var existingExercises: [Exercise]

    // 01 · Identificación
    @State private var name: String = ""
    @State private var nameIsManual: Bool = false
    @State private var showingGenerateConfirm = false
    @State private var showingDuplicateChoice = false
    @FocusState private var nameFocused: Bool

    // 02 · Configuración
    @State private var muscleGroup: MuscleGroup = .chest
    /// Sin valor por defecto: el equipamiento lo elige el usuario, y es obligatorio.
    @State private var equipmentType: EquipmentType?
    @State private var targetRepsMin = 6
    @State private var targetRepsMax = 8
    @State private var restSeconds = 90

    // 03 · Ejecución
    /// `nil` hasta que el usuario elige el tipo: es obligatorio para guardar.
    @State private var isCompound: Bool? = nil
    @State private var requiresStraps = false
    @State private var pattern: ExerciseFamily?
    @State private var grip: ExerciseGrip?
    @State private var gripWidth: ExerciseGripWidth?

    // 04 · Músculos implicados
    @State private var primaryMuscles: [MuscleGroup] = [.chest]
    @State private var secondaryMuscles: [MuscleGroup] = []

    // 05 · Análisis y 06 · Notas
    @State private var whyGoodExercise = ""
    @State private var whyBadExercise = ""
    @State private var whenRecommended = ""
    @State private var whenNotRecommended = ""
    @State private var notes = ""

    @State private var saveErrorMessage: String?

    public init() {}

    public var body: some View {
        NavigationStack {
            ZStack {
                TechnicalGridBackground()

                ScrollView {
                    LazyVStack(spacing: 14.0) {
                        identityPanel
                        configurationPanel
                        executionPanel
                        musclesPanel
                        analysisPanel
                        notesPanel

                        Color.clear.frame(height: 8.0)
                    }
                    .padding(.horizontal, 16.0)
                    .padding(.vertical, 16.0)
                }
                .scrollIndicators(.hidden)
            }
            .preferredColorScheme(.dark)
            .tint(EndfieldPalette.accentYellow)
            .navigationTitle("NUEVO EJERCICIO")
            .navigationBarTitleDisplayMode(.inline)
            .withKeyboardDismiss()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("LISTO") { requestSave() }
                        .fontWeight(.bold)
                        .disabled(!canSave)
                }
            }
            .onChange(of: pattern) { _, newValue in
                // Limpia la configuración que el nuevo patrón no usa.
                if newValue?.showsGrip != true { grip = nil }
                if newValue?.showsGripWidth != true { gripWidth = nil }
                refreshSuggestedName()
            }
            .onChange(of: grip) { _, _ in refreshSuggestedName() }
            .onChange(of: gripWidth) { _, _ in refreshSuggestedName() }
            .onChange(of: equipmentType) { _, _ in refreshSuggestedName() }
            .onChange(of: isCompound) { _, newValue in
                if let newValue { applyDefaultTargetReps(for: newValue) }
            }
            .alert("¿Cambiar el nombre?", isPresented: $showingGenerateConfirm) {
                Button("Cambiar", role: .destructive) { applyGeneratedName() }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text("¿Seguro que quieres cambiar el nombre a uno generado por nosotros?")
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

    // MARK: - 01 · Identificación

    private var identityPanel: some View {
        TacticalPanel(code: "01", title: "IDENTIFICACIÓN", contentPadding: 12.0) {
            VStack(alignment: .leading, spacing: 6.0) {
                Text("NOMBRE")
                    .font(EndfieldFont.label(8.0))
                    .tracking(1.2)
                    .foregroundStyle(EndfieldPalette.textSecondary)

                TextField("Nombre del ejercicio", text: $name)
                    .tacticalField()
                    .focused($nameFocused)
                    .onChange(of: name) { _, newValue in
                        if newValue != suggestedName { nameIsManual = true }
                    }
                    .accessibilityLabel("Nombre del ejercicio")

                GenerateNameButton {
                    requestGenerateName()
                }

                Text("Escribe el nombre o pulsa GENERAR NOMBRE para usar el que propone la app.")
                    .font(EndfieldFont.label(8.0))
                    .foregroundStyle(EndfieldPalette.textSecondary)

                if let match: String = matchingExistingName {
                    Text("Ya existe «\(match)».")
                        .font(EndfieldFont.label(8.0))
                        .foregroundStyle(EndfieldPalette.accentRed)
                }
            }
        }
    }

    // MARK: - 02 · Configuración

    private var configurationPanel: some View {
        TacticalPanel(code: "02", title: "CONFIGURACIÓN", contentPadding: 12.0) {
            VStack(alignment: .leading, spacing: 10.0) {
                ExerciseMenuRow(
                    code: "MSC",
                    title: "Grupo muscular objetivo",
                    currentValue: muscleGroup.rawValue
                ) {
                    ForEach(MuscleGroup.primarySelectionCases) { group in
                        Button {
                            muscleGroup = group
                            primaryMuscles = [group]
                        } label: {
                            Text(group.rawValue)
                        }
                    }
                }

                ExerciseMenuRow(
                    code: "EQP",
                    title: "Equipamiento",
                    currentValue: equipmentType?.rawValue ?? "Sin elegir"
                ) {
                    ForEach(EquipmentType.allCases) { equipment in
                        Button {
                            equipmentType = equipment
                        } label: {
                            Text(equipment.rawValue)
                        }
                    }
                }

                Rectangle()
                    .fill(EndfieldPalette.borderSubtle)
                    .frame(height: 1.0)

                TacticalStepperRow(
                    code: "MIN",
                    title: "Repeticiones mínimas",
                    value: $targetRepsMin,
                    range: 1...50
                )
                .onChange(of: targetRepsMin) { _, newValue in
                    if newValue > targetRepsMax { targetRepsMax = newValue }
                }

                TacticalStepperRow(
                    code: "MAX",
                    title: "Repeticiones máximas",
                    value: $targetRepsMax,
                    range: 1...50
                )
                .onChange(of: targetRepsMax) { _, newValue in
                    if newValue < targetRepsMin { targetRepsMin = newValue }
                }

                TacticalStepperRow(
                    code: "RST",
                    title: "Descanso (segundos)",
                    value: $restSeconds,
                    range: 30...300,
                    step: 15,
                    unit: "s"
                )
            }
        }
    }

    // MARK: - 03 · Ejecución

    private var executionPanel: some View {
        TacticalPanel(code: "03", title: "EJECUCIÓN", contentPadding: 12.0) {
            VStack(alignment: .leading, spacing: 10.0) {
                Text("TIPO DE MOVIMIENTO")
                    .font(EndfieldFont.label(8.0))
                    .tracking(1.2)
                    .foregroundStyle(EndfieldPalette.textSecondary)

                HStack(spacing: 6.0) {
                    ExerciseSegmentButton(title: "COMPLEJO", isSelected: isCompound == true) {
                        isCompound = true
                    }
                    ExerciseSegmentButton(title: "AISLAMIENTO", isSelected: isCompound == false) {
                        isCompound = false
                    }
                }

                if isCompound == nil {
                    Text("Elige el tipo de movimiento para poder guardar el ejercicio.")
                        .font(EndfieldFont.label(8.0))
                        .foregroundStyle(EndfieldPalette.textSecondary)
                }

                ExerciseMenuRow(
                    code: "PAT",
                    title: "Patrón de movimiento",
                    currentValue: pattern?.label ?? "Sin elegir"
                ) {
                    Button { pattern = nil } label: { Text("Sin elegir") }
                    ForEach(ExerciseFamily.allCases) { option in
                        Button { pattern = option } label: { Text(option.label) }
                    }
                }

                // El agarre solo importa en remos y tracciones verticales.
                if pattern?.showsGrip == true {
                    ExerciseMenuRow(
                        code: "AGR",
                        title: "Agarre",
                        currentValue: grip?.label ?? "Sin agarre"
                    ) {
                        Button {
                            grip = nil
                        } label: {
                            Text("Sin agarre")
                        }
                        ForEach(ExerciseGrip.allCases) { option in
                            Button { grip = option } label: { Text(option.label) }
                        }
                    }
                }

                // El ancho importa en press y en remos/tracciones.
                if pattern?.showsGripWidth == true {
                    ExerciseMenuRow(
                        code: "ANC",
                        title: "Ancho de agarre",
                        currentValue: gripWidth?.label ?? "Sin ancho"
                    ) {
                        Button { gripWidth = nil } label: { Text("Sin ancho") }
                        ForEach(ExerciseGripWidth.allCases) { option in
                            Button { gripWidth = option } label: { Text(option.label) }
                        }
                    }
                }

                Rectangle()
                    .fill(EndfieldPalette.borderSubtle)
                    .frame(height: 1.0)

                Toggle(isOn: $requiresStraps) {
                    Text("REQUIERE STRAPS")
                        .font(EndfieldFont.label(9.0))
                        .tracking(0.8)
                        .foregroundStyle(EndfieldPalette.textPrimary)
                }
                .tint(EndfieldPalette.accentYellow)
            }
        }
    }

    // MARK: - 04 · Músculos implicados

    private var musclesPanel: some View {
        TacticalPanel(code: "04", title: "MÚSCULOS IMPLICADOS", contentPadding: 12.0) {
            VStack(alignment: .leading, spacing: 12.0) {
                AnatomicalMuscleMapView(
                    primaryMuscles: primaryMuscles,
                    secondaryMuscles: secondaryMuscles
                )

                MuscleSelectionGrid(
                    title: "Principales",
                    code: "PRI",
                    selection: $primaryMuscles,
                    tint: EndfieldPalette.accentYellow,
                    groups: MuscleGroup.primarySelectionCases
                )

                MuscleSelectionGrid(
                    title: "Secundarios",
                    code: "SEC",
                    selection: $secondaryMuscles,
                    tint: EndfieldPalette.accentCyan,
                    groups: MuscleGroup.secondarySelectionCases
                )
            }
        }
    }

    // MARK: - 05 · Análisis y 06 · Notas

    private var analysisPanel: some View {
        TacticalPanel(code: "05", title: "ANÁLISIS BIOMECÁNICO", contentPadding: 12.0) {
            VStack(alignment: .leading, spacing: 12.0) {
                BiomechanicalTextEditor(title: "Por qué es un buen ejercicio", code: "A-01", text: $whyGoodExercise)
                BiomechanicalTextEditor(title: "Por qué no es un buen ejercicio", code: "A-02", text: $whyBadExercise)
                BiomechanicalTextEditor(title: "Cuándo se recomienda", code: "A-03", text: $whenRecommended)
                BiomechanicalTextEditor(title: "Cuándo NO se recomienda", code: "A-04", text: $whenNotRecommended)
            }
        }
    }

    private var notesPanel: some View {
        TacticalPanel(code: "06", title: "NOTAS", contentPadding: 12.0) {
            TextField("Notas apuntadas del ejercicio", text: $notes, axis: .vertical)
                .lineLimit(2...6)
                .tacticalField()
                .accessibilityLabel("Notas del ejercicio")
        }
    }

    // MARK: - Nombre

    private var suggestedName: String {
        let options = ExerciseNameOptions(
            pattern: pattern,
            grip: grip,
            gripWidth: gripWidth,
            equipmentLabel: equipmentType?.rawValue
        )
        return ExerciseNameGenerator.suggestedName(for: options) ?? ""
    }

    /// Pide confirmación solo si ya hay texto escrito; con el campo vacío genera sin avisar.
    private func requestGenerateName() {
        guard !suggestedName.isEmpty else { return }
        if trimmedName.isEmpty {
            applyGeneratedName()
        } else {
            showingGenerateConfirm = true
        }
    }

    private func applyGeneratedName() {
        guard !suggestedName.isEmpty else { return }
        name = suggestedName
        nameIsManual = false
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
        let names: [String] = existingExercises.map { (exercise: Exercise) -> String in exercise.name }
        guard ExerciseNameGenerator.isDuplicate(trimmedName, amongExisting: names) else { return nil }
        let key: String = ExerciseNameGenerator.duplicateKey(for: trimmedName)
        return names.first { (candidate: String) -> Bool in
            ExerciseNameGenerator.duplicateKey(for: candidate) == key
        }
    }

    private var canSave: Bool {
        !trimmedName.isEmpty && !primaryMuscles.isEmpty && equipmentType != nil && isCompound != nil
    }

    // MARK: - Guardado

    private func requestSave() {
        guard canSave else { return }
        if matchingExistingName != nil {
            showingDuplicateChoice = true
        } else {
            save()
        }
    }

    private func save() {
        let primary: [MuscleGroup] = primaryMuscles
        let newExercise = Exercise(
            name: trimmedName,
            muscleGroup: primary.first ?? .chest,
            equipmentType: equipmentType ?? .dumbbell,
            requiresStraps: requiresStraps,
            targetRepsMin: targetRepsMin,
            targetRepsMax: targetRepsMax,
            defaultRestCondition: .timer(seconds: restSeconds),
            isCompound: isCompound ?? true,
            primaryMuscles: primary,
            secondaryMuscles: secondaryMuscles,
            whyGoodExercise: whyGoodExercise,
            whyBadExercise: whyBadExercise,
            whenRecommended: whenRecommended,
            whenNotRecommended: whenNotRecommended,
            notes: notes
        )
        newExercise.hasCustomEquipment = true
        newExercise.hasCustomRestCondition = true
        newExercise.hasCustomRequiresStraps = requiresStraps
        modelContext.insert(newExercise)
        // El usuario ha elegido el tipo: el ejercicio ya no está pendiente.
        modelContext.insert(ExerciseClassificationMark(exerciseID: newExercise.id))

        // Solo se guarda fila de opciones si el usuario eligió algo.
        if pattern != nil || grip != nil {
            modelContext.insert(ExerciseOptions(
                exerciseID: newExercise.id,
                patternRaw: pattern?.rawValue,
                gripRaw: grip?.rawValue,
                gripWidthRaw: gripWidth?.rawValue
            ))
        }

        // Si falla, se retira lo insertado y la hoja sigue abierta con los datos.
        guard PersistenceService.saveOrRollback(modelContext, operation: "guardar el ejercicio") else {
            saveErrorMessage = "No se ha podido crear el ejercicio. Tus datos siguen en el formulario: vuelve a pulsar LISTO."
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
