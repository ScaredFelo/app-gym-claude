import Foundation
import SwiftData

// MARK: - Migración del braquial

/// Ajusta a la regla del catálogo el braquial de los ejercicios guardados que lo
/// nombran: en los curl martillo es principal junto al bíceps y grupo objetivo;
/// en el resto el bíceps sigue como principal y el braquial pasa a secundario.
/// (La versión 1 de esta migración dejaba el braquial como principal en todos.)
///
/// Reglas:
/// - Solo toca ejercicios cuyo texto de catálogo nombra el braquial, sin
///   personalización manual de principales ni de secundarios. Un ejercicio
///   personalizado no se toca.
/// - Solo cambia los campos de músculos (`primaryMusclesRaw`,
///   `secondaryMusclesRaw` y el grupo objetivo que deriva del principal). No
///   cambia el `id`, el nombre, el esquema SwiftData ni el historial.
/// - Antes de escribir guarda una copia de los valores anteriores en
///   Application Support. Si la copia no se puede escribir, no migra nada.
/// - Idempotente: los ejercicios que ya tienen el braquial como principal se
///   saltan, y la bandera solo se marca tras guardar correctamente.
enum BrachialisMuscleMigration {

    static let flagKey: String = "brachialisMuscleMigrationV2"
    static let backupFileName: String = "brachialis-muscle-migration-backup-v2.json"

    /// Valores anteriores de un ejercicio, tal como estaban antes de migrar.
    struct BackupEntry: Codable, Equatable {
        let id: UUID
        let name: String
        let muscleGroupRaw: String
        let primaryMusclesRaw: String
        let secondaryMusclesRaw: String
    }

    /// `true` si el texto de catálogo del ejercicio nombra el braquial.
    /// «Braquiorradial» no cuenta: no contiene la palabra «braquial».
    static func namesBrachialis(_ exercise: Exercise) -> Bool {
        let text: String = exercise.catalogPrimaryMusclesText + " " + exercise.catalogSecondaryMusclesText
        return ExerciseRules.normalizedName(text).contains("braquial")
    }

    /// Carpeta por defecto de la copia previa.
    static func defaultBackupDirectory() -> URL? {
        return FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)
            .first?
            .appendingPathComponent("AppGymMigrations", isDirectory: true)
    }

    @MainActor
    static func runIfNeeded(
        context: ModelContext,
        defaults: UserDefaults = .standard,
        backupDirectory: URL? = BrachialisMuscleMigration.defaultBackupDirectory()
    ) {
        guard !defaults.bool(forKey: flagKey) else { return }

        do {
            let exercises: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
            let provenance: [UUID: MuscleClassificationProvenance] = try ExerciseKnowledgeService.batchProvenanceReader(context)

            // Sin personalización manual y con una clasificación distinta de la
            // regla del catálogo (martillo: braquial y bíceps principales; resto:
            // bíceps principal y braquial secundario).
            let pending: [Exercise] = exercises.filter { (exercise: Exercise) -> Bool in
                guard namesBrachialis(exercise) else { return false }
                let flags: MuscleClassificationProvenance? = provenance[exercise.id]
                guard !(flags?.hasCustomPrimary ?? false), !(flags?.hasCustomSecondary ?? false) else {
                    return false
                }
                let target: (primary: [MuscleGroup], secondary: [MuscleGroup]) = ExerciseRules.catalogMuscles(
                    primaryRaw: exercise.catalogPrimaryMusclesText,
                    secondaryRaw: exercise.catalogSecondaryMusclesText
                )
                return exercise.primaryMuscles != target.primary
                    || exercise.secondaryMuscles != target.secondary
            }

            guard !pending.isEmpty else {
                defaults.set(true, forKey: flagKey)
                return
            }

            // Copia previa. Si ya existe, es la de un intento anterior que no
            // llegó a marcar la bandera: contiene los valores originales y no
            // se sobrescribe. Sin copia no se migra nada.
            guard let directory: URL = backupDirectory else {
                print("[Braquial] Sin carpeta para la copia previa: no se migra.")
                return
            }
            let backupURL: URL = directory.appendingPathComponent(backupFileName)
            if !FileManager.default.fileExists(atPath: backupURL.path) {
                let entries: [BackupEntry] = pending.map { (exercise: Exercise) -> BackupEntry in
                    BackupEntry(
                        id: exercise.id,
                        name: exercise.name,
                        muscleGroupRaw: exercise.muscleGroupRaw,
                        primaryMusclesRaw: exercise.primaryMusclesRaw,
                        secondaryMusclesRaw: exercise.secondaryMusclesRaw
                    )
                }
                let encoder: JSONEncoder = JSONEncoder()
                encoder.outputFormatting = [.sortedKeys]
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                try encoder.encode(entries).write(to: backupURL, options: .atomic)
            }

            for exercise in pending {
                let muscles: (primary: [MuscleGroup], secondary: [MuscleGroup]) = ExerciseRules.catalogMuscles(
                    primaryRaw: exercise.catalogPrimaryMusclesText,
                    secondaryRaw: exercise.catalogSecondaryMusclesText
                )
                // El setter del principal deja el braquial como grupo objetivo.
                exercise.primaryMuscles = muscles.primary
                exercise.secondaryMuscles = muscles.secondary
            }

            guard PersistenceService.saveOrRollback(context, operation: "migrar el braquial") else {
                return
            }
            print("[Braquial] Migrados \(pending.count) ejercicios. Copia previa: \(backupURL.path)")
            defaults.set(true, forKey: flagKey)
        } catch {
            print("[Braquial] No se pudo completar la migración: \(error)")
        }
    }
}
