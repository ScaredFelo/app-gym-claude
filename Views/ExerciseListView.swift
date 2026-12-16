import SwiftUI
import SwiftData
#if canImport(UIKit)
import UIKit
#endif

public struct ExerciseListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Exercise.name) private var exercises: [Exercise]

    /// Mismo estado y mismas reglas de filtrado que el selector de sustitución
    /// de ejercicios: una sola implementación.
    @State private var filter = ExerciseFilterState()
    @State private var showingAddModal = false
    @State private var selectedExerciseForDetail: Exercise?
    @State private var selectedExerciseToEdit: Exercise?
    /// Explicación de por qué un ejercicio no se ha borrado. `nil` cuando la
    /// última operación se completó o no hay ningún aviso pendiente.
    @State private var deletionMessage: String?

    public var body: some View {
        NavigationStack {
            ZStack {
                TechnicalGridBackground()

                VStack(spacing: 10.0) {
                    // Filter Chips
                    filterSection

                    // Exercises List
                    List {
                        ForEach(Array(filteredExercises.enumerated()), id: \.element.id) { index, exercise in
                            ExerciseRowView(exercise: exercise, index: index)
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    guard selectedExerciseToEdit == nil else { return }
                                    selectedExerciseForDetail = exercise
                                }
                                .onLongPressGesture(minimumDuration: 0.45) {
                                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                    selectedExerciseToEdit = exercise
                                }
                                .accessibilityHint("Toca para ver el detalle y mantén pulsado para editar")
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .listRowInsets(EdgeInsets(top: 3.0, leading: 16.0, bottom: 3.0, trailing: 16.0))
                        }
                        .onDelete(perform: deleteExercises)
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                }
            }
            .navigationTitle("EJERCICIOS")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: { showingAddModal = true }) {
                        Image(systemName: "plus")
                            .font(EndfieldFont.mono(12.0, weight: .bold))
                            .foregroundStyle(EndfieldPalette.accentYellow)
                    }
                    .accessibilityLabel("Nuevo ejercicio")
                }
            }
            .sheet(isPresented: $showingAddModal) {
                AddExerciseView()
            }
            .sheet(item: $selectedExerciseForDetail) { exercise in
                ExerciseDetailSheetView(exercise: exercise)
            }
            .sheet(item: $selectedExerciseToEdit) { exercise in
                ExerciseSettingsView(exercise: exercise)
            }
            .searchable(text: $filter.searchText, prompt: "Buscar ejercicio...")
            .alert(
                "EJERCICIO NO ELIMINADO",
                isPresented: Binding(
                    get: { deletionMessage != nil },
                    set: { (isPresented: Bool) in
                        if !isPresented { deletionMessage = nil }
                    }
                )
            ) {
                Button("Entendido", role: .cancel) {
                    deletionMessage = nil
                }
            } message: {
                Text(deletionMessage ?? "")
            }
        }
    }

    private var filterSection: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5.0) {
                // All button
                FilterChip(title: "Todos", isSelected: filter.selectedMuscleGroup == nil && filter.selectedEquipment == nil) {
                    filter.selectedMuscleGroup = nil
                    filter.selectedEquipment = nil
                }

                // Muscle Groups
                ForEach(MuscleGroup.allCases) { group in
                    FilterChip(title: group.shortName, isSelected: filter.selectedMuscleGroup == group) {
                        filter.selectedMuscleGroup = (filter.selectedMuscleGroup == group) ? nil : group
                    }
                }
            }
            .padding(.horizontal, 16.0)
            .padding(.vertical, 2.0)
        }
    }

    private var filteredExercises: [Exercise] {
        filter.apply(to: exercises)
    }

    /// Borra solo los ejercicios que no dejan ningún dato histórico ni rutina
    /// rota. La política y el guardado viven en `ExerciseDeletionService`; la
    /// vista únicamente muestra el motivo cuando se bloquea el borrado.
    private func deleteExercises(at offsets: IndexSet) {
        // Se toma una foto de los objetivos antes de mutar la consulta: al
        // borrar, `filteredExercises` cambia y los índices dejarían de ser
        // válidos.
        let targets: [Exercise] = offsets.compactMap { (index: Int) -> Exercise? in
            guard filteredExercises.indices.contains(index) else { return nil }
            return filteredExercises[index]
        }

        var messages: [String] = []
        for exercise in targets {
            let outcome: ExerciseDeletionService.Outcome = ExerciseDeletionService.delete(
                exercise,
                context: modelContext
            )
            if let message: String = outcome.message(for: exercise) {
                messages.append(message)
            }
        }

        guard !messages.isEmpty else { return }
        deletionMessage = messages.joined(separator: "\n\n")
    }
}

// MARK: - Filter Chip

/// Pestaña angular horizontal: activa en amarillo táctico con texto negro.
struct FilterChip: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title.uppercased())
                .font(EndfieldFont.mono(10.0, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(isSelected ? EndfieldPalette.bgPrimary : EndfieldPalette.textSecondary)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 11.0)
                .padding(.vertical, 8.0)
                .background(isSelected ? EndfieldPalette.accentYellow : EndfieldPalette.bgPanel)
                .clipShape(ChamferedRectangle(cut: 4.0))
                .overlay {
                    ChamferedRectangle(cut: 4.0)
                        .stroke(
                            isSelected ? EndfieldPalette.accentYellow : EndfieldPalette.borderSubtle,
                            lineWidth: 1.0
                        )
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }
}

// MARK: - Exercise Row

struct ExerciseRowView: View {
    let exercise: Exercise
    let index: Int

    init(exercise: Exercise, index: Int = 0) {
        self.exercise = exercise
        self.index = index
    }

    var body: some View {
        HStack(spacing: 9.0) {
            Text(String(format: "%02d", index + 1))
                .font(EndfieldFont.mono(10.0, weight: .bold))
                .monospacedDigit()
                .foregroundStyle(EndfieldPalette.accentYellow.opacity(0.85))
                .frame(width: 24.0, alignment: .leading)

            VStack(alignment: .leading, spacing: 5.0) {
                Text(exercise.name.uppercased())
                    .font(EndfieldFont.mono(12.0, weight: .bold))
                    .foregroundStyle(EndfieldPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)

                HStack(spacing: 5.0) {
                    TacticalTagBadge(text: exercise.muscleGroup.shortName, tint: EndfieldPalette.textSecondary)
                    TacticalTagBadge(text: exercise.equipmentType.rawValue, tint: EndfieldPalette.accentCyan)
                    TacticalTagBadge(text: exercise.targetRangeLabel, tint: EndfieldPalette.accentYellow)

                    if exercise.requiresStraps {
                        TacticalTagBadge(text: "STRAPS", tint: EndfieldPalette.accentRed)
                    }

                    Spacer(minLength: 0.0)
                }
            }

            Image(systemName: "chevron.right")
                .font(EndfieldFont.mono(9.0, weight: .bold))
                .foregroundStyle(EndfieldPalette.textSecondary)
        }
        .padding(.horizontal, 10.0)
        .padding(.vertical, 10.0)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(EndfieldPalette.bgPanel)
        .clipShape(ChamferedRectangle(cut: 8.0))
        .overlay {
            ChamferedRectangle(cut: 8.0)
                .stroke(EndfieldPalette.borderSubtle, lineWidth: 1.0)
        }
        .accessibilityElement(children: .combine)
    }
}
