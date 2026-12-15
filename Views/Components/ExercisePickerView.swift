import SwiftUI
import SwiftData

/// Selector de ejercicios para **añadir** uno nuevo.
///
/// Contrato intacto: la vista solo recibe `onSelect`, devuelve el ejercicio
/// elegido y se cierra. No hay selección múltiple ni confirmación adicional, así
/// que la misma vista sirve en `EditRoutineView` y en `ActiveWorkoutView`.
///
/// El aspecto sigue la identidad «Endfield» y las reglas de filtrado son las
/// mismas que usa la pestaña Ejercicios y el selector de sustitución: el estado
/// y las coincidencias viven en `ExerciseFilterState`, y los chips son el
/// `FilterChip` compartido. Esta vista no decide nada por su cuenta.
struct ExercisePickerView: View {
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    let onSelect: (Exercise) -> Void

    @State private var filter = ExerciseFilterState()
    /// Una sola selección por apertura. La hoja tarda en cerrarse y una
    /// segunda pulsación no debe añadir el mismo ejercicio dos veces.
    @State private var isSelecting = false

    private var filteredExercises: [Exercise] {
        filter.apply(to: exercises)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                TechnicalGridBackground()

                VStack(spacing: 8.0) {
                    header
                    searchField
                    filterBar

                    if filteredExercises.isEmpty {
                        emptyState
                    } else {
                        exerciseList
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Text("CANCELAR")
                            .font(EndfieldFont.mono(11.0, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(EndfieldPalette.textSecondary)
                    }
                    .accessibilityLabel("Cerrar el selector sin añadir ningún ejercicio")
                }

                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        filter.reset()
                    } label: {
                        Text("LIMPIAR")
                            .font(EndfieldFont.mono(11.0, weight: .bold))
                            .tracking(1.0)
                            .foregroundStyle(EndfieldPalette.accentYellow)
                    }
                    .disabled(!filter.hasActiveCriteria)
                    .accessibilityLabel("Limpiar la búsqueda y los filtros")
                }
            }
        }
        .preferredColorScheme(.dark)
        .tint(EndfieldPalette.accentYellow)
    }

    // MARK: - Cabecera

    /// Cabecera técnica: código `EX.ADD`, recuento de resultados y línea
    /// divisoria. Se combina en un único elemento de VoiceOver con rasgo de
    /// cabecera, porque es información de contexto y no un control.
    private var header: some View {
        VStack(alignment: .leading, spacing: 0.0) {
            HStack(spacing: 6.0) {
                Text("EX.ADD")
                    .font(EndfieldFont.mono(9.0, weight: .heavy))
                    .tracking(1.0)
                    .foregroundStyle(EndfieldPalette.accentYellow)
                    .padding(.horizontal, 4.0)
                    .padding(.vertical, 1.0)
                    .overlay {
                        ChamferedRectangle(cut: 3.0)
                            .stroke(EndfieldPalette.accentYellow.opacity(0.45), lineWidth: 1.0)
                    }
                    .fixedSize()

                Rectangle()
                    .fill(EndfieldPalette.borderSubtle)
                    .frame(height: 1.0)

                Text(resultCountText)
                    .font(EndfieldFont.label(8.0))
                    .tracking(0.8)
                    .monospacedDigit()
                    .foregroundStyle(EndfieldPalette.textSecondary)
                    .fixedSize()
            }
            .padding(.bottom, 9.0)

            Text("AÑADIR EJERCICIO")
                .font(EndfieldFont.mono(16.0, weight: .heavy))
                .foregroundStyle(EndfieldPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Rectangle()
                .fill(EndfieldPalette.borderSubtle)
                .frame(height: 1.0)
                .padding(.top, 8.0)
        }
        .padding(.horizontal, 16.0)
        .padding(.top, 8.0)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var resultCountText: String {
        let count: Int = filteredExercises.count
        return count == 1 ? "1 RESULTADO" : "\(count) RESULTADOS"
    }

    // MARK: - Búsqueda

    /// Búsqueda por nombre en el mismo campo angular del resto de la app. La
    /// comparación la hace `ExerciseFilterState`, que ya ignora mayúsculas y
    /// minúsculas.
    private var searchField: some View {
        HStack(spacing: 8.0) {
            Image(systemName: "magnifyingglass")
                .font(EndfieldFont.mono(11.0, weight: .bold))
                .foregroundStyle(EndfieldPalette.accentCyan)
                .fixedSize()

            TextField("Buscar ejercicio...", text: $filter.searchText)
                .tacticalField()
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.search)
                .accessibilityLabel("Buscar ejercicio por nombre")
        }
        .padding(.horizontal, 16.0)
    }

    // MARK: - Filtros

    /// Tres filas compactas —músculo, material y tipo— con los mismos chips y
    /// las mismas reglas que la pestaña Ejercicios y el selector de sustitución.
    /// Cada fila se desplaza en horizontal para no recortar valores ni empujar
    /// la lista fuera de la pantalla.
    private var filterBar: some View {
        VStack(spacing: 6.0) {
            filterRow(label: "MÚSCULO") {
                FilterChip(
                    title: "Todos",
                    isSelected: filter.selectedMuscleGroup == nil
                ) {
                    filter.selectedMuscleGroup = nil
                }

                ForEach(MuscleGroup.allCases) { group in
                    FilterChip(
                        title: group.shortName,
                        isSelected: filter.selectedMuscleGroup == group
                    ) {
                        filter.selectedMuscleGroup = (filter.selectedMuscleGroup == group) ? nil : group
                    }
                }
            }

            filterRow(label: "MATERIAL") {
                FilterChip(
                    title: "Todos",
                    isSelected: filter.selectedEquipment == nil
                ) {
                    filter.selectedEquipment = nil
                }

                ForEach(EquipmentType.allCases) { equipment in
                    FilterChip(
                        title: equipment.rawValue,
                        isSelected: filter.selectedEquipment == equipment
                    ) {
                        filter.selectedEquipment = (filter.selectedEquipment == equipment) ? nil : equipment
                    }
                }
            }

            filterRow(label: "TIPO") {
                FilterChip(
                    title: "Todos",
                    isSelected: filter.selectedIsCompound == nil
                ) {
                    filter.selectedIsCompound = nil
                }

                FilterChip(
                    title: "Compuesto",
                    isSelected: filter.selectedIsCompound == true
                ) {
                    filter.selectedIsCompound = (filter.selectedIsCompound == true) ? nil : true
                }

                FilterChip(
                    title: "Aislamiento",
                    isSelected: filter.selectedIsCompound == false
                ) {
                    filter.selectedIsCompound = (filter.selectedIsCompound == false) ? nil : false
                }
            }
        }
        .padding(.vertical, 4.0)
    }

    private func filterRow<Chips: View>(
        label: String,
        @ViewBuilder chips: () -> Chips
    ) -> some View {
        HStack(spacing: 8.0) {
            Text(label)
                .font(EndfieldFont.label(8.0))
                .tracking(1.0)
                .foregroundStyle(EndfieldPalette.textSecondary)
                .frame(width: 56.0, alignment: .leading)
                .fixedSize()

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5.0) {
                    chips()
                }
                .padding(.trailing, 16.0)
            }
        }
        .padding(.leading, 16.0)
    }

    // MARK: - Lista

    private var exerciseList: some View {
        List {
            ForEach(filteredExercises) { exercise in
                Button {
                    select(exercise)
                } label: {
                    ExercisePickerRow(exercise: exercise)
                }
                .buttonStyle(.plain)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(
                    EdgeInsets(top: 3.0, leading: 16.0, bottom: 3.0, trailing: 16.0)
                )
                .accessibilityLabel("Añadir \(exercise.name)")
                .accessibilityHint("Se añade el ejercicio y el selector se cierra.")
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
    }

    private var emptyState: some View {
        VStack(spacing: 0.0) {
            Spacer(minLength: 0.0)

            TacticalPanel(code: "EX.404", title: "SIN RESULTADOS", contentPadding: 12.0) {
                VStack(alignment: .leading, spacing: 10.0) {
                    Text("Ningún ejercicio cumple la búsqueda ni los filtros actuales.")
                        .font(EndfieldFont.mono(10.0))
                        .foregroundStyle(EndfieldPalette.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if filter.hasActiveCriteria {
                        Button {
                            filter.reset()
                        } label: {
                            HStack(spacing: 8.0) {
                                Image(systemName: "arrow.counterclockwise")
                                    .font(EndfieldFont.mono(11.0, weight: .bold))

                                Text("RESTABLECER FILTROS")
                                    .font(EndfieldFont.mono(11.0, weight: .bold))
                                    .tracking(1.0)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        .buttonStyle(EndfieldSecondaryButtonStyle(tint: EndfieldPalette.accentYellow))
                        .accessibilityLabel("Restablecer la búsqueda y los filtros")
                    }
                }
            }
            .padding(.horizontal, 16.0)
            .accessibilityElement(children: .contain)

            Spacer(minLength: 0.0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Acciones

    /// Única acción de selección: devuelve el ejercicio y cierra el selector.
    /// Las pulsaciones siguientes se ignoran mientras la hoja se cierra.
    private func select(_ exercise: Exercise) {
        guard !isSelecting else { return }
        isSelecting = true
        onSelect(exercise)
        dismiss()
    }
}

// MARK: - Fila

/// Fila del selector de alta: nombre, músculo y material con etiquetas
/// tácticas, y la marca de añadir en amarillo. La zona táctil mide al menos
/// 44 pt de alto.
private struct ExercisePickerRow: View {
    let exercise: Exercise

    var body: some View {
        HStack(spacing: 9.0) {
            VStack(alignment: .leading, spacing: 5.0) {
                Text(exercise.name.uppercased())
                    .font(EndfieldFont.mono(12.0, weight: .bold))
                    .foregroundStyle(EndfieldPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                HStack(spacing: 5.0) {
                    TacticalTagBadge(
                        text: exercise.muscleGroup.shortName,
                        tint: EndfieldPalette.textSecondary
                    )

                    TacticalTagBadge(
                        text: exercise.equipmentType.rawValue,
                        tint: EndfieldPalette.accentCyan
                    )

                    Spacer(minLength: 0.0)
                }
            }

            Image(systemName: "plus")
                .font(EndfieldFont.mono(10.0, weight: .bold))
                .foregroundStyle(EndfieldPalette.accentYellow)
                .frame(width: 26.0, height: 26.0)
                .background(
                    ChamferedRectangle(cut: 3.0)
                        .fill(EndfieldPalette.accentYellow.opacity(0.12))
                )
                .overlay {
                    ChamferedRectangle(cut: 3.0)
                        .stroke(EndfieldPalette.accentYellow.opacity(0.5), lineWidth: 1.0)
                }
                .fixedSize()
        }
        .padding(.horizontal, 10.0)
        .padding(.vertical, 10.0)
        .frame(maxWidth: .infinity, minHeight: 44.0, alignment: .leading)
        .background(EndfieldPalette.bgPanel)
        .clipShape(ChamferedRectangle(cut: 8.0))
        .overlay {
            ChamferedRectangle(cut: 8.0)
                .stroke(EndfieldPalette.borderSubtle, lineWidth: 1.0)
        }
        .contentShape(Rectangle())
    }
}
