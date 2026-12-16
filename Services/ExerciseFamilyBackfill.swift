import Foundation
import SwiftData

// MARK: - Relleno de familias del catálogo

/// Rellena `ExerciseOptions` para los ejercicios del catálogo que aún no tienen
/// fila. Es idempotente y nunca modifica lo que el usuario ya ha elegido.
///
/// Reglas:
/// - Solo crea filas nuevas. Un ejercicio con fila (elegida por el usuario o
///   rellenada antes) no se toca.
/// - Solo actúa sobre ejercicios cuyo nombre aparece en
///   `ExerciseFamilyAssignments`. Los creados por el usuario quedan fuera, salvo
///   que su nombre coincida con el del catálogo.
/// - No cambia nombres, UUID, equipamiento, rutinas ni historial.
/// - La bandera solo se marca tras guardar correctamente: si falla, se reintenta
///   en el próximo arranque.
enum ExerciseFamilyBackfill {

    static let flagKey: String = "exerciseFamilyBackfillV1"

    @MainActor
    static func runIfNeeded(context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: flagKey) else { return }

        do {
            let exercises: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
            let rows: [ExerciseOptions] = try context.fetch(FetchDescriptor<ExerciseOptions>())
            let existingIDs: Set<UUID> = Set(rows.map { (row: ExerciseOptions) -> UUID in row.exerciseID })

            var created: Int = 0
            for exercise in exercises where !existingIDs.contains(exercise.id) {
                guard let assignment = ExerciseFamilyAssignments.assignment(forName: exercise.name) else {
                    continue
                }
                context.insert(ExerciseOptions(
                    exerciseID: exercise.id,
                    patternRaw: assignment.family.rawValue,
                    gripRaw: assignment.grip?.rawValue,
                    gripWidthRaw: assignment.gripWidth?.rawValue
                ))
                created += 1
            }

            guard created > 0 else {
                defaults.set(true, forKey: flagKey)
                return
            }

            guard PersistenceService.saveOrRollback(context, operation: "asignar familias del catálogo") else {
                return
            }
            defaults.set(true, forKey: flagKey)
        } catch {
            print("[Familias] No se pudo completar el relleno de familias: \(error)")
        }
    }
}
