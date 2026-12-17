import Foundation
import SwiftData

// MARK: - Migración de nombres de la simplificación de duplicados

/// Renombra y reasigna en el dispositivo los ejercicios que tienen un nombre
/// antiguo de la simplificación de duplicados (`ExerciseAliasCatalog.legacyRenames`).
///
/// Reglas:
/// - Agrupa los ejercicios antiguos por su nombre definitivo.
/// - Si ya existe un ejercicio con el nombre definitivo, ese es el que se conserva.
///   Si no, se conserva uno de los antiguos (el de UUID menor, para que sea
///   determinista) y se le pone el nombre definitivo. Su UUID no cambia.
/// - Los demás antiguos del grupo se eliminan tras reasignar sus referencias al
///   que se conserva:
///   - Rutinas (`RoutineExercise.exercise`).
///   - Sesiones de entrenamiento (`WorkoutSession.exerciseRecords`, campo
///     `exerciseID` de cada registro). El nombre guardado en cada registro
///     (`exerciseName`) se deja como estaba.
///   - Opciones (`ExerciseOptions`): si el que se conserva no tiene fila, se mueve la
///     del antiguo; si no, se descarta la del antiguo.
///   - Procedencia de músculos (`ExerciseMuscleProvenance`) del antiguo: se elimina.
/// - No cambia el esquema SwiftData ni modifica otros ejercicios.
/// - Idempotente: tras guardar, no quedan nombres antiguos y la bandera evita repetirlo.
/// - La bandera solo se marca tras guardar correctamente. Si falla, se reintenta en el próximo arranque.
enum ExerciseNameSimplificationMigration {

    static let flagKey: String = "exerciseNameSimplificationV1"

    @MainActor
    static func runIfNeeded(context: ModelContext, defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: flagKey) else { return }

        do {
            let exercises: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
            let legacy: [Exercise] = exercises.filter { (exercise: Exercise) -> Bool in
                ExerciseAliasCatalog.definitiveName(forLegacyName: exercise.name) != nil
            }
            guard !legacy.isEmpty else {
                defaults.set(true, forKey: flagKey)
                return
            }

            let groups: [String: [Exercise]] = Dictionary(grouping: legacy) { (exercise: Exercise) -> String in
                ExerciseAliasCatalog.definitiveName(forLegacyName: exercise.name) ?? exercise.name
            }

            let routineLinks: [RoutineExercise] = try context.fetch(FetchDescriptor<RoutineExercise>())
            let sessions: [WorkoutSession] = try context.fetch(FetchDescriptor<WorkoutSession>())
            let options: [ExerciseOptions] = try context.fetch(FetchDescriptor<ExerciseOptions>())
            let provenance: [ExerciseMuscleProvenance] = try context.fetch(FetchDescriptor<ExerciseMuscleProvenance>())

            var renamed: Int = 0
            var removed: Int = 0

            for (target, members) in groups.sorted(by: { $0.key < $1.key }) {
                let sortedMembers: [Exercise] = members.sorted {
                    $0.id.uuidString < $1.id.uuidString
                }

                // Un ejercicio ya llamado como el definitivo tiene prioridad.
                let keeper: Exercise
                if let existing: Exercise = exercises.first(where: { (exercise: Exercise) -> Bool in
                    exercise.name == target && !members.contains(where: { $0 === exercise })
                }) {
                    keeper = existing
                } else {
                    keeper = sortedMembers[0]
                    keeper.name = target
                    renamed += 1
                }

                var keeperHasOptions: Bool = options.contains { $0.exerciseID == keeper.id }

                for old in sortedMembers where old !== keeper {
                    for link in routineLinks where link.exercise === old {
                        link.exercise = keeper
                    }
                    for session in sessions {
                        // Los ejercicios de una sesión están en `exerciseRecords`
                        // (guardados como JSON). Solo se reescribe si hay cambios.
                        var records: [WorkoutExerciseRecord] = session.exerciseRecords
                        var recordsChanged: Bool = false
                        for index in records.indices where records[index].exerciseID == old.id {
                            records[index].exerciseID = keeper.id
                            recordsChanged = true
                        }
                        if recordsChanged { session.exerciseRecords = records }
                    }

                    for row in options where row.exerciseID == old.id {
                        if !keeperHasOptions {
                            row.exerciseID = keeper.id
                            keeperHasOptions = true
                        } else {
                            context.delete(row)
                        }
                    }

                    for row in provenance where row.exerciseID == old.id {
                        context.delete(row)
                    }

                    context.delete(old)
                    removed += 1
                }
            }

            guard PersistenceService.saveOrRollback(context, operation: "simplificar nombres de ejercicios") else {
                return
            }
            print("[Ejercicios] Simplificación de nombres: \(renamed) renombrados, \(removed) fusionados.")
            defaults.set(true, forKey: flagKey)
        } catch {
            print("[Ejercicios] No se pudo completar la simplificación de nombres: \(error)")
        }
    }
}
