import Foundation
import SwiftData

// MARK: - Opciones del ejercicio (patrón de movimiento y agarre)

/// Datos elegidos en EJE.03 que no existen en `Exercise`: patrón de movimiento
/// y agarre. Se guardan en una tabla propia, igual que
/// `ExerciseMuscleProvenance`, para no cambiar el checksum de `Exercise` ni de
/// las versiones de esquema anteriores.
///
/// La fila se identifica por `Exercise.id`. Un ejercicio puede no tener fila:
/// significa «sin opciones elegidas», que es el estado de todos los ejercicios
/// existentes. Los valores se guardan como texto (`rawValue`) para que una
/// versión futura pueda añadir opciones sin romper la lectura de las antiguas.
/// Un valor desconocido se trata como «sin elegir».
@Model
public final class ExerciseOptions {
    /// `Exercise.id` del ejercicio al que pertenecen las opciones.
    public var exerciseID: UUID
    /// Patrón de movimiento (`ExercisePattern.rawValue`), o `nil` si no se eligió.
    public var patternRaw: String?
    /// Agarre (`ExerciseGrip.rawValue`), o `nil` si no aplica.
    public var gripRaw: String?
    /// Ancho del agarre (`ExerciseGripWidth.rawValue`), o `nil` si no aplica.
    public var gripWidthRaw: String?

    public init(
        exerciseID: UUID,
        patternRaw: String? = nil,
        gripRaw: String? = nil,
        gripWidthRaw: String? = nil
    ) {
        self.exerciseID = exerciseID
        self.patternRaw = patternRaw
        self.gripRaw = gripRaw
        self.gripWidthRaw = gripWidthRaw
    }
}

// MARK: - Lectura y borrado

extension ExerciseOptions {
    /// Opciones guardadas de un ejercicio, o `nil` si no tiene fila.
    /// Un fallo de lectura se propaga: nunca se interpreta como «sin opciones».
    static func options(for exerciseID: UUID, in context: ModelContext) throws -> ExerciseOptions? {
        var descriptor = FetchDescriptor<ExerciseOptions>(
            predicate: #Predicate<ExerciseOptions> { row in
                row.exerciseID == exerciseID
            }
        )
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    /// Borra la fila de opciones de un ejercicio que se elimina. No guarda nada
    /// por su cuenta: la operación que llama decide cuándo guardar.
    static func removeRows(for exerciseID: UUID, in context: ModelContext) throws {
        let descriptor = FetchDescriptor<ExerciseOptions>(
            predicate: #Predicate<ExerciseOptions> { row in
                row.exerciseID == exerciseID
            }
        )
        for row in try context.fetch(descriptor) {
            context.delete(row)
        }
    }
}
