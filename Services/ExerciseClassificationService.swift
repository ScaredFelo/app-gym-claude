import Foundation
import SwiftData

// MARK: - Clasificación obligatoria compuesto / aislamiento

/// Decide qué ejercicios ya tienen el tipo de movimiento confirmado y cuáles
/// quedan pendientes.
///
/// Reglas:
/// - Ejercicio del catálogo (`ExerciseCatalog.json`, columna «Tipo»): se clasifica
///   con el tipo del catálogo. Si el valor guardado era otro, se corrige.
/// - Ejercicio sembrado por la app (`MockDataGenerator.officialExerciseNames`):
///   se clasifica con el tipo que ya tiene. No se cambia.
/// - Cualquier otro ejercicio (creado o importado por el usuario): queda
///   **pendiente** hasta que el usuario elija el tipo.
/// - No toca UUID, rutinas, sesiones ni historial.
/// - Idempotente: solo actúa sobre ejercicios sin marca. Se ejecuta en cada
///   arranque, después del sembrado y de la migración de nombres.
enum ExerciseClassificationService {

    /// Origen de una clasificación conocida para un nombre de ejercicio.
    enum KnownSource: Equatable {
        /// El catálogo fija el tipo.
        case catalog(isCompound: Bool)
        /// Ejercicio sembrado por la app: conserva el tipo que ya tenga.
        case official
    }

    /// Clasificación conocida para un nombre, o `nil` si es un ejercicio del usuario.
    /// La comparación ignora mayúsculas, acentos y espacios sobrantes.
    static func knownSource(forName name: String) -> KnownSource? {
        let key: String = ExerciseRules.normalizedName(name)
        guard !key.isEmpty else { return nil }

        if let record: CatalogUniqueExerciseRecord = catalogRecordsByKey[key] {
            return .catalog(isCompound: isCompoundType(record.typeRaw))
        }
        if MockDataGenerator.officialExerciseNames.contains(key) {
            return .official
        }
        return nil
    }

    /// Valor de migración para copias antiguas que no traen la marca: se
    /// clasifica solo lo que el catálogo o la app reconocen.
    static func legacyIsClassified(name: String) -> Bool {
        return knownSource(forName: name) != nil
    }

    /// Tipo de movimiento de una fila del catálogo.
    static func isCompoundType(_ typeRaw: String) -> Bool {
        return typeRaw.lowercased().contains("complej")
    }

    /// Clasifica lo pendiente que el catálogo o la app reconocen, y elimina las
    /// marcas de ejercicios que ya no existen. Solo guarda si cambió algo.
    @MainActor
    static func runIfNeeded(context: ModelContext) {
        guard ExerciseClassificationMark.isAvailable(in: context) else { return }
        do {
            let exercises: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
            let rows: [ExerciseClassificationMark] = try context.fetch(FetchDescriptor<ExerciseClassificationMark>())
            let existingIDs: Set<UUID> = Set(exercises.map { (exercise: Exercise) -> UUID in exercise.id })
            let markedIDs: Set<UUID> = Set(rows.map { (row: ExerciseClassificationMark) -> UUID in row.exerciseID })

            var changed: Bool = false

            for row in rows where !existingIDs.contains(row.exerciseID) {
                context.delete(row)
                changed = true
            }

            for exercise in exercises where !markedIDs.contains(exercise.id) {
                guard let source: KnownSource = knownSource(forName: exercise.name) else {
                    // Pendiente: lo crea o importa el usuario.
                    continue
                }
                if case .catalog(let isCompound) = source, exercise.isCompound != isCompound {
                    exercise.isCompound = isCompound
                }
                context.insert(ExerciseClassificationMark(exerciseID: exercise.id))
                changed = true
            }

            guard changed else { return }
            _ = PersistenceService.save(context, operation: "clasificar ejercicios del catálogo")
        } catch {
            print("[Clasificación] No se pudo completar la clasificación: \(error)")
        }
    }

    // MARK: Catálogo indexado por nombre normalizado

    /// Filas «Ejercicios únicos» del catálogo empaquetado, indexadas por nombre
    /// normalizado. Vacío si el catálogo no se puede cargar.
    private static let catalogRecordsByKey: [String: CatalogUniqueExerciseRecord] = {
        guard let file: ExerciseCatalogFile = ExerciseCatalogStore.shared?.file else { return [:] }
        var records: [String: CatalogUniqueExerciseRecord] = [:]
        for record in file.uniqueExercises {
            records[ExerciseRules.normalizedName(record.name)] = record
        }
        return records
    }()
}
