import Foundation

// MARK: - Ancla de posición del entrenamiento

/// Posición lógica del entrenamiento dentro de la lista de ejercicios.
///
/// Guarda el `RoutineExercise.id` de la tarjeta visible, **nunca** el índice de
/// la fila: el índice deja de ser válido en cuanto se añade, se quita o se
/// reordena un ejercicio, mientras que el identificador de la aparición de
/// rutina sobrevive a cualquier cambio de estructura.
///
/// La restauración es de un solo uso: `consumeRestorationTarget` devuelve el
/// ancla como máximo una vez por salida a segundo plano. Así una vuelta a
/// primer plano no puede encadenar desplazamientos, ni repetirse en cada
/// reevaluación del cuerpo de la vista.
///
/// No hay ninguna vía para modificar el ancla desde una lectura de pulsaciones,
/// desde el cambio de altura del HUD o desde la visibilidad del diagnóstico del
/// sensor: la única entrada es `recordVisibleCard`, que la vista informa desde
/// el binding de desplazamiento.
struct ActiveWorkoutScrollAnchor: Equatable {

    /// Tarjeta que la lista considera visible ahora mismo.
    private(set) var visibleCardID: UUID?
    /// Ancla pendiente de restaurar tras volver a primer plano.
    private(set) var storedCardID: UUID?

    /// `true` si hay una posición guardada pendiente de consumir.
    var hasStoredAnchor: Bool {
        return storedCardID != nil
    }

    init(visibleCardID: UUID? = nil, storedCardID: UUID? = nil) {
        self.visibleCardID = visibleCardID
        self.storedCardID = storedCardID
    }

    /// La lista informa de la tarjeta visible. Un `nil` significa que el
    /// contenido no está sobre ninguna tarjeta (por ejemplo, el HUD en la parte
    /// superior) y no se guarda como ancla.
    mutating func recordVisibleCard(_ cardID: UUID?) {
        visibleCardID = cardID
    }

    /// Se abandona la escena: la posición actual queda guardada.
    ///
    /// Una captura **sin** tarjeta visible no elimina un ancla ya guardada. La
    /// aplicación pasa dos veces por la salida (`.inactive` y `.background`) y,
    /// entre las dos transiciones, la lista puede quedarse sin tarjeta visible;
    /// la segunda captura no puede borrar la posición válida de la primera. Si
    /// nunca hubo un identificador válido, el ancla sigue vacía y al volver no
    /// se desplaza nada.
    mutating func captureForBackground() {
        guard let visibleCardID else { return }
        storedCardID = visibleCardID
    }

    /// Se vuelve a la escena: devuelve el ancla a restaurar **una sola vez**.
    ///
    /// - Si no hay ancla guardada, devuelve `nil` (no se desplaza nada).
    /// - Si el ejercicio anclado ya no está en la lista, descarta el ancla y
    ///   devuelve `nil`: se conserva la posición actual, sin inventar destino.
    /// - En cualquier caso el ancla queda consumida, así que una segunda
    ///   llamada en la misma vuelta no repite el desplazamiento.
    mutating func consumeRestorationTarget(availableCardIDs: [UUID]) -> UUID? {
        guard let target: UUID = storedCardID else { return nil }
        storedCardID = nil
        guard availableCardIDs.contains(target) else { return nil }
        return target
    }

    /// Confirma el ancla después de restaurarla, para que la posición visible
    /// refleje el mismo ejercicio que se acaba de recuperar.
    mutating func confirmRestoration(_ cardID: UUID) {
        visibleCardID = cardID
    }
}
