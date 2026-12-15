import Foundation

// MARK: - Músculos objetivo de una rutina

/// Conjunto de músculos que trabaja una rutina completa, ya agregado.
///
/// Las listas llegan normalizadas **por ejercicio** y unidas después. Por eso
/// pueden contener a la vez varias porciones del deltoides: cada ejercicio
/// aporta como máximo una, y la rutina puede juntar las tres. Aplicar
/// `MuscleGroup.normalizedPrimaryList` al resultado descartaría porciones
/// reales, así que aquí no se hace: es el mismo criterio que
/// `ProgressMuscleMapService.role(for:highlightedMuscles:)` usa para el
/// agregado semanal del mapa de Progreso.
struct RoutineMuscleTargets: Equatable {

    /// Músculos que algún ejercicio de la rutina trabaja como principales, en
    /// el orden estable de `MuscleGroup.allCases`.
    let primaryMuscles: [MuscleGroup]

    /// Músculos que solo aparecen como secundarios en la rutina y no son
    /// principales en ningún ejercicio.
    let secondaryMuscles: [MuscleGroup]

    /// `false` si no se pudo leer la personalización muscular. En ese caso no
    /// se entrega ninguna lista: la vista no debe iluminar músculos que el
    /// usuario pudo haber quitado a mano.
    let isAvailable: Bool

    /// Sin lectura válida de la procedencia no se puede afirmar nada.
    static let unavailable: RoutineMuscleTargets = RoutineMuscleTargets(
        primaryMuscles: [],
        secondaryMuscles: [],
        isAvailable: false
    )

    /// Hay al menos un músculo que representar en el mapa.
    var hasMuscles: Bool {
        return !primaryMuscles.isEmpty || !secondaryMuscles.isEmpty
    }
}

// MARK: - Agregación

/// Agrega los músculos objetivo de los ejercicios de una rutina.
///
/// La regla de normalización individual vive en `MuscleGroup` y en
/// `ExerciseKnowledgeService.resolvedInfo(for:provenance:)`. Este servicio no
/// la duplica ni la sustituye: la aplica **por ejercicio** y solo después une
/// los resultados. El agregado no se vuelve a normalizar nunca.
enum RoutineMuscleTargetService {

    /// Músculos objetivo de la rutina, en el orden en que se van a ejecutar
    /// sus ejercicios.
    ///
    /// - Parameters:
    ///   - appearances: apariciones de la rutina. Las que no tienen ejercicio
    ///     se ignoran.
    ///   - provenance: marcas de personalización por `Exercise.id`. `nil`
    ///     significa que no se pudieron leer y no autoriza a inventar
    ///     músculos.
    static func targets(
        for appearances: [RoutineExercise],
        provenance: [UUID: MuscleClassificationProvenance]?
    ) -> RoutineMuscleTargets {
        guard let provenance else { return .unavailable }

        var primary: Set<MuscleGroup> = []
        var secondary: Set<MuscleGroup> = []

        for appearance in appearances {
            guard let exercise: Exercise = appearance.exercise else { continue }

            let flags: MuscleClassificationProvenance = provenance[exercise.id] ?? .none
            let info: ResolvedExerciseInfo = ExerciseKnowledgeService.resolvedInfo(
                for: exercise,
                provenance: flags
            )

            // `resolvedInfo` ya devuelve las listas normalizadas de **este**
            // ejercicio: como máximo una porción del deltoides como principal y
            // el hombro agrupado como secundario. Se unen tal cual.
            for muscle in info.primaryMuscles where muscle != .cardio {
                primary.insert(muscle)
            }
            for muscle in info.secondaryMuscles where muscle != .cardio {
                secondary.insert(muscle)
            }
        }

        // Un músculo que es principal en cualquier ejercicio no puede
        // representarse además como secundario.
        secondary.subtract(primary)

        // Si alguna porción del deltoides es principal en la rutina, el hombro
        // secundario no puede decidir qué porción encender: se descarta en
        // lugar de iluminar porciones que la rutina no trabaja. Es la misma
        // regla que aplica el resolutor de un ejercicio individual.
        if primary.contains(.shoulder)
            || primary.contains(where: { (muscle: MuscleGroup) -> Bool in
                return muscle.isDeltoidSubdivision
            }) {
            secondary.remove(.shoulder)
        }

        return RoutineMuscleTargets(
            primaryMuscles: ordered(primary),
            secondaryMuscles: ordered(secondary),
            isAvailable: true
        )
    }

    /// Orden estable e independiente del orden de los ejercicios: el mismo
    /// conjunto produce siempre la misma lista.
    private static func ordered(_ muscles: Set<MuscleGroup>) -> [MuscleGroup] {
        return MuscleGroup.allCases.filter { (muscle: MuscleGroup) -> Bool in
            return muscles.contains(muscle)
        }
    }
}
