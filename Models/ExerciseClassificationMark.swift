import Foundation
import SwiftData

// MARK: - Clasificación confirmada (compuesto / aislamiento)

/// Marca que indica que el tipo de movimiento (`Exercise.isCompound`) está
/// confirmado: lo fija el catálogo, lo sembró la app o lo eligió el usuario.
///
/// Un ejercicio **sin fila** está pendiente de clasificar. En la práctica solo
/// quedan pendientes los ejercicios creados o importados por el usuario.
///
/// Es una tabla propia, igual que `ExerciseOptions`, para no cambiar el
/// checksum de `Exercise` ni de las versiones de esquema anteriores (ver
/// `AppSchemaV11` en `App.swift`). La fila se identifica por `Exercise.id`.
/// No guarda el tipo: el valor sigue en `Exercise.isCompound`.
@Model
public final class ExerciseClassificationMark {
    /// `Exercise.id` del ejercicio con el tipo confirmado.
    public var exerciseID: UUID

    public init(exerciseID: UUID) {
        self.exerciseID = exerciseID
    }
}

// MARK: - Lectura y escritura

extension ExerciseClassificationMark {
    /// `true` si el contenedor del contexto incluye esta tabla. Las versiones
    /// de esquema anteriores a la 11 no la tienen: leerla o escribirla allí fallaría.
    static func isAvailable(in context: ModelContext) -> Bool {
        let name: String = String(describing: ExerciseClassificationMark.self)
        return context.container.schema.entities.contains { (entity: Schema.Entity) -> Bool in
            entity.name == name
        }
    }

    /// `true` si el ejercicio tiene el tipo confirmado. Sin tabla disponible
    /// devuelve `false`. Un fallo de lectura se propaga: nunca se interpreta
    /// como «clasificado».
    static func isClassified(exerciseID: UUID, in context: ModelContext) throws -> Bool {
        guard isAvailable(in: context) else { return false }
        var descriptor = FetchDescriptor<ExerciseClassificationMark>(
            predicate: #Predicate<ExerciseClassificationMark> { row in
                row.exerciseID == exerciseID
            }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).isEmpty == false
    }

    /// Conjunto de ejercicios con el tipo confirmado (una sola consulta).
    /// `nil` si la tabla no existe en este contenedor: no se sabe, no es «pendiente».
    static func classifiedIDs(in context: ModelContext) throws -> Set<UUID>? {
        guard isAvailable(in: context) else { return nil }
        let rows: [ExerciseClassificationMark] = try context.fetch(FetchDescriptor<ExerciseClassificationMark>())
        return Set(rows.map { (row: ExerciseClassificationMark) -> UUID in row.exerciseID })
    }

    /// Añade o quita la marca de un ejercicio. No guarda por su cuenta: la
    /// operación que llama decide cuándo guardar.
    static func setClassified(_ classified: Bool, exerciseID: UUID, in context: ModelContext) throws {
        guard isAvailable(in: context) else { return }
        let existing: Bool = try isClassified(exerciseID: exerciseID, in: context)
        if classified, !existing {
            context.insert(ExerciseClassificationMark(exerciseID: exerciseID))
        } else if !classified, existing {
            let descriptor = FetchDescriptor<ExerciseClassificationMark>(
                predicate: #Predicate<ExerciseClassificationMark> { row in
                    row.exerciseID == exerciseID
                }
            )
            for row in try context.fetch(descriptor) {
                context.delete(row)
            }
        }
    }
}
