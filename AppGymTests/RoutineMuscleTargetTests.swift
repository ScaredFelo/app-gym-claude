import XCTest
import Foundation
import SwiftData

@testable import AppGym

// MARK: - Músculos objetivo de la rutina (ROUTINE PREVIEW 02)

/// Agregación de los músculos objetivo de una rutina para el mapa anatómico de
/// la previsualización.
///
/// La regla que se comprueba es la del deltoides: cada ejercicio se normaliza
/// por separado (como máximo una porción principal) y **después** se unen los
/// resultados. La normalización individual nunca se aplica al conjunto, porque
/// descartaría porciones que la rutina sí trabaja.
final class RoutineMuscleTargetTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUpWithError() throws {
        try super.setUpWithError()
        // Esquema vivo del repositorio. Esta fase no cambia el esquema: el
        // contenedor es solo para poder construir las entidades de prueba.
        let schema: Schema = Schema(versionedSchema: AppSchemaV9.self)
        let configuration: ModelConfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try ModelContainer(for: schema, configurations: [configuration])
        context = ModelContext(container)
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
        try super.tearDownWithError()
    }

    // MARK: - Utilidades

    private func makeExercise(
        _ name: String,
        primary: [MuscleGroup],
        secondary: [MuscleGroup] = [],
        trackingMode: ExerciseTrackingMode = .reps
    ) -> Exercise {
        let exercise: Exercise = Exercise(
            name: name,
            muscleGroup: primary.first ?? .chest,
            primaryMuscles: primary,
            secondaryMuscles: secondary,
            trackingMode: trackingMode
        )
        context.insert(exercise)
        return exercise
    }

    private func makeAppearance(_ exercise: Exercise, order: Int = 0) -> RoutineExercise {
        let appearance: RoutineExercise = RoutineExercise(
            exercise: exercise,
            defaultSets: 3,
            targetRepsMin: 8,
            targetRepsMax: 10,
            sortOrder: order
        )
        context.insert(appearance)
        return appearance
    }

    private func targets(
        _ appearances: [RoutineExercise],
        provenance: [UUID: MuscleClassificationProvenance]? = [:]
    ) -> RoutineMuscleTargets {
        return RoutineMuscleTargetService.targets(for: appearances, provenance: provenance)
    }

    private func aggregateRole(_ muscle: MuscleGroup, in targets: RoutineMuscleTargets) -> MuscleHighlightRole {
        return MuscleHighlightResolver.role(
            for: muscle,
            primaryMuscles: targets.primaryMuscles,
            secondaryMuscles: targets.secondaryMuscles,
            scope: .aggregate
        )
    }

    // MARK: - 1-3. Un ejercicio con una sola porción del deltoides

    func testSingleExerciseWithAnteriorDeltoidKeepsOnlyThatPortion() {
        let exercise: Exercise = makeExercise("Press militar", primary: [.deltoidAnterior])
        let result: RoutineMuscleTargets = targets([makeAppearance(exercise)])

        XCTAssertTrue(result.isAvailable)
        XCTAssertEqual(result.primaryMuscles, [.deltoidAnterior])
        XCTAssertTrue(result.secondaryMuscles.isEmpty)
        XCTAssertEqual(aggregateRole(.deltoidAnterior, in: result), .primary)
        XCTAssertEqual(aggregateRole(.deltoidLateral, in: result), .inactive)
        XCTAssertEqual(aggregateRole(.deltoidPosterior, in: result), .inactive)
    }

    func testSingleExerciseWithLateralDeltoidKeepsOnlyThatPortion() {
        let exercise: Exercise = makeExercise("Elevaciones laterales", primary: [.deltoidLateral])
        let result: RoutineMuscleTargets = targets([makeAppearance(exercise)])

        XCTAssertEqual(result.primaryMuscles, [.deltoidLateral])
        XCTAssertEqual(aggregateRole(.deltoidLateral, in: result), .primary)
        XCTAssertEqual(aggregateRole(.deltoidAnterior, in: result), .inactive)
        XCTAssertEqual(aggregateRole(.deltoidPosterior, in: result), .inactive)
    }

    func testSingleExerciseWithPosteriorDeltoidKeepsOnlyThatPortion() {
        let exercise: Exercise = makeExercise("Pájaros", primary: [.deltoidPosterior])
        let result: RoutineMuscleTargets = targets([makeAppearance(exercise)])

        XCTAssertEqual(result.primaryMuscles, [.deltoidPosterior])
        XCTAssertEqual(aggregateRole(.deltoidPosterior, in: result), .primary)
        XCTAssertEqual(aggregateRole(.deltoidAnterior, in: result), .inactive)
        XCTAssertEqual(aggregateRole(.deltoidLateral, in: result), .inactive)
    }

    // MARK: - 4-6. Rutinas con varias porciones

    func testRoutineWithAnteriorAndLateralKeepsBothPortions() {
        let press: Exercise = makeExercise("Press militar", primary: [.deltoidAnterior])
        let lateral: Exercise = makeExercise("Elevaciones laterales", primary: [.deltoidLateral])

        let result: RoutineMuscleTargets = targets([
            makeAppearance(press, order: 0),
            makeAppearance(lateral, order: 1)
        ])

        XCTAssertEqual(Set(result.primaryMuscles), Set([.deltoidAnterior, .deltoidLateral]))
        XCTAssertEqual(result.primaryMuscles.count, 2)
        XCTAssertEqual(aggregateRole(.deltoidAnterior, in: result), .primary)
        XCTAssertEqual(aggregateRole(.deltoidLateral, in: result), .primary)
        XCTAssertEqual(aggregateRole(.deltoidPosterior, in: result), .inactive)
    }

    func testRoutineWithLateralAndPosteriorKeepsBothPortions() {
        let lateral: Exercise = makeExercise("Elevaciones laterales", primary: [.deltoidLateral])
        let rear: Exercise = makeExercise("Pájaros", primary: [.deltoidPosterior])

        let result: RoutineMuscleTargets = targets([
            makeAppearance(lateral, order: 0),
            makeAppearance(rear, order: 1)
        ])

        XCTAssertEqual(Set(result.primaryMuscles), Set([.deltoidLateral, .deltoidPosterior]))
        XCTAssertEqual(result.primaryMuscles.count, 2)
        XCTAssertEqual(aggregateRole(.deltoidLateral, in: result), .primary)
        XCTAssertEqual(aggregateRole(.deltoidPosterior, in: result), .primary)
    }

    func testRoutineWithTheThreePortionsKeepsThemAll() {
        let press: Exercise = makeExercise("Press militar", primary: [.deltoidAnterior])
        let lateral: Exercise = makeExercise("Elevaciones laterales", primary: [.deltoidLateral])
        let rear: Exercise = makeExercise("Pájaros", primary: [.deltoidPosterior])

        let result: RoutineMuscleTargets = targets([
            makeAppearance(press, order: 0),
            makeAppearance(lateral, order: 1),
            makeAppearance(rear, order: 2)
        ])

        XCTAssertEqual(Set(result.primaryMuscles), Set(MuscleGroup.deltoidSubdivisions))
        XCTAssertEqual(result.primaryMuscles.count, 3)
        for portion in MuscleGroup.deltoidSubdivisions {
            XCTAssertEqual(aggregateRole(portion, in: result), .primary)
        }
    }

    // MARK: - 7-8. Repeticiones y cobertura entre varios ejercicios

    func testRoutineWithRepeatedMusclesCountsEachOnce() {
        let bench: Exercise = makeExercise("Press banca", primary: [.chest], secondary: [.triceps])
        let flyes: Exercise = makeExercise("Aperturas", primary: [.chest], secondary: [.triceps])
        let row: Exercise = makeExercise("Remo", primary: [.lats], secondary: [.biceps])

        let result: RoutineMuscleTargets = targets([
            makeAppearance(bench, order: 0),
            makeAppearance(flyes, order: 1),
            makeAppearance(row, order: 2)
        ])

        XCTAssertEqual(Set(result.primaryMuscles), Set([.chest, .lats]))
        XCTAssertEqual(result.primaryMuscles.count, 2)
        XCTAssertEqual(Set(result.secondaryMuscles), Set([.triceps, .biceps]))
        XCTAssertEqual(result.secondaryMuscles.count, 2)
    }

    func testRoutineThatCoversTheThreePortionsAcrossExercisesLightsAllThree() {
        // Ningún ejercicio declara dos porciones a la vez: la tercera parte de
        // una rutina de hombro puede completar el mapa entre tres ejercicios.
        let anterior: Exercise = makeExercise("Press militar", primary: [.deltoidAnterior, .chest])
        let lateral: Exercise = makeExercise("Elevaciones laterales", primary: [.deltoidLateral])
        let posterior: Exercise = makeExercise("Pájaros", primary: [.deltoidPosterior, .upperBack])

        let result: RoutineMuscleTargets = targets([
            makeAppearance(anterior, order: 0),
            makeAppearance(lateral, order: 1),
            makeAppearance(posterior, order: 2)
        ])

        XCTAssertEqual(Set(result.primaryMuscles), Set([.deltoidAnterior, .deltoidLateral, .deltoidPosterior, .chest, .upperBack]))
        for portion in MuscleGroup.deltoidSubdivisions {
            XCTAssertEqual(aggregateRole(portion, in: result), .primary)
        }
    }

    // MARK: - 9. Sin músculos identificados

    func testRoutineWithoutIdentifiedMusclesReturnsEmptyTargetsWithoutError() {
        let exercise: Exercise = makeExercise("Ejercicio sin clasificar", primary: [])
        let appearance: RoutineExercise = makeAppearance(exercise)
        let provenance: [UUID: MuscleClassificationProvenance] = [
            exercise.id: MuscleClassificationProvenance(hasCustomPrimary: true, hasCustomSecondary: true)
        ]

        let result: RoutineMuscleTargets = targets([appearance], provenance: provenance)

        XCTAssertTrue(result.isAvailable)
        XCTAssertTrue(result.primaryMuscles.isEmpty)
        XCTAssertTrue(result.secondaryMuscles.isEmpty)
        XCTAssertFalse(result.hasMuscles)
        XCTAssertEqual(aggregateRole(.chest, in: result), .inactive)
    }

    func testRoutineWithoutAppearancesReturnsEmptyTargetsWithoutError() {
        let result: RoutineMuscleTargets = targets([])

        XCTAssertTrue(result.isAvailable)
        XCTAssertFalse(result.hasMuscles)
    }

    func testAppearanceWithoutExerciseIsIgnored() {
        let bench: Exercise = makeExercise("Press banca", primary: [.chest])
        let orphan: RoutineExercise = RoutineExercise(exercise: nil, defaultSets: 3, sortOrder: 0)
        context.insert(orphan)

        let result: RoutineMuscleTargets = targets([makeAppearance(bench, order: 1), orphan])

        XCTAssertEqual(result.primaryMuscles, [.chest])
    }

    // MARK: - 10. Normalización individual intacta

    func testIndividualNormalizationStillCollapsesTheDeltoid() {
        // La normalización del modelo (un ejercicio) no ha cambiado.
        let normalized: [MuscleGroup] = MuscleGroup.normalizedPrimaryList([
            .deltoidAnterior,
            .deltoidLateral
        ])
        XCTAssertEqual(normalized, [.deltoidAnterior])

        // El resolutor de la ficha del ejercicio sigue apagando la porción que
        // no es la principal.
        XCTAssertEqual(
            MuscleHighlightResolver.role(
                for: .deltoidLateral,
                primaryMuscles: [.deltoidAnterior, .deltoidLateral],
                secondaryMuscles: []
            ),
            .inactive
        )
        XCTAssertEqual(
            MuscleHighlightResolver.role(
                for: .deltoidAnterior,
                primaryMuscles: [.deltoidAnterior, .deltoidLateral],
                secondaryMuscles: []
            ),
            .primary
        )
    }

    func testAggregateScopeLightsEveryPortionWhileSingleScopeCollapsesThem() {
        let primary: [MuscleGroup] = [.deltoidAnterior, .deltoidLateral, .deltoidPosterior]

        for portion in MuscleGroup.deltoidSubdivisions {
            XCTAssertEqual(
                MuscleHighlightResolver.role(
                    for: portion,
                    primaryMuscles: primary,
                    secondaryMuscles: [],
                    scope: .aggregate
                ),
                .primary
            )
        }

        // El ámbito de un ejercicio individual mantiene el comportamiento
        // anterior: solo la primera porción del hombro se ilumina.
        XCTAssertEqual(
            MuscleHighlightResolver.role(
                for: .deltoidAnterior,
                primaryMuscles: primary,
                secondaryMuscles: [],
                scope: .singleExercise
            ),
            .primary
        )
        XCTAssertEqual(
            MuscleHighlightResolver.role(
                for: .deltoidLateral,
                primaryMuscles: primary,
                secondaryMuscles: [],
                scope: .singleExercise
            ),
            .inactive
        )
        XCTAssertEqual(
            MuscleHighlightResolver.role(
                for: .deltoidPosterior,
                primaryMuscles: primary,
                secondaryMuscles: [],
                scope: .singleExercise
            ),
            .inactive
        )
    }

    // MARK: - Principales y secundarios

    func testSecondaryMuscleNeverBecomesPrimary() {
        let exercise: Exercise = makeExercise("Press banca", primary: [.chest], secondary: [.triceps])
        let result: RoutineMuscleTargets = targets([makeAppearance(exercise)])

        XCTAssertEqual(result.primaryMuscles, [.chest])
        XCTAssertEqual(result.secondaryMuscles, [.triceps])
        XCTAssertEqual(aggregateRole(.triceps, in: result), .secondary)
        XCTAssertEqual(aggregateRole(.chest, in: result), .primary)
    }

    func testShoulderSecondaryIsDroppedWhenAPortionIsPrimary() {
        let press: Exercise = makeExercise("Press militar", primary: [.deltoidAnterior])
        let row: Exercise = makeExercise("Remo", primary: [.lats], secondary: [.shoulder])

        let result: RoutineMuscleTargets = targets([
            makeAppearance(press, order: 0),
            makeAppearance(row, order: 1)
        ])

        XCTAssertEqual(result.secondaryMuscles, [])
        XCTAssertEqual(aggregateRole(.deltoidLateral, in: result), .inactive)
        XCTAssertEqual(aggregateRole(.deltoidPosterior, in: result), .inactive)
    }

    func testShoulderSecondaryLightsTheWholeMuscleWhenNoPortionIsPrimary() {
        let row: Exercise = makeExercise("Remo", primary: [.lats], secondary: [.shoulder])
        let result: RoutineMuscleTargets = targets([makeAppearance(row)])

        XCTAssertEqual(result.secondaryMuscles, [.shoulder])
        XCTAssertEqual(aggregateRole(.deltoidAnterior, in: result), .secondary)
        XCTAssertEqual(aggregateRole(.deltoidLateral, in: result), .secondary)
        XCTAssertEqual(aggregateRole(.deltoidPosterior, in: result), .secondary)
    }

    func testCardioWorkDoesNotLightTheAnatomicalMap() {
        let cardio: Exercise = makeExercise(
            "Cinta",
            primary: [.cardio],
            trackingMode: .minutes
        )
        // Sin inferencia: las dos listas se toman tal cual están guardadas.
        let provenance: [UUID: MuscleClassificationProvenance] = [
            cardio.id: MuscleClassificationProvenance(hasCustomPrimary: true, hasCustomSecondary: true)
        ]
        let result: RoutineMuscleTargets = targets([makeAppearance(cardio)], provenance: provenance)

        XCTAssertTrue(result.primaryMuscles.isEmpty)
        XCTAssertFalse(result.hasMuscles)
    }

    // MARK: - Procedencia

    func testUnavailableProvenanceReturnsNoTargets() {
        let bench: Exercise = makeExercise("Press banca", primary: [.chest])

        let result: RoutineMuscleTargets = targets([makeAppearance(bench)], provenance: nil)

        XCTAssertFalse(result.isAvailable)
        XCTAssertTrue(result.primaryMuscles.isEmpty)
        XCTAssertTrue(result.secondaryMuscles.isEmpty)
    }

    func testCustomEmptyPrimaryListDoesNotReappearInTheAggregate() {
        let exercise: Exercise = makeExercise("Press banca", primary: [.chest])
        // El usuario vació la lista principal a mano: la clasificación del
        // catálogo no debe volver a rellenarla al agregar la rutina.
        exercise.primaryMusclesRaw = ""

        let provenance: [UUID: MuscleClassificationProvenance] = [
            exercise.id: MuscleClassificationProvenance(hasCustomPrimary: true)
        ]

        let result: RoutineMuscleTargets = targets(
            [makeAppearance(exercise)],
            provenance: provenance
        )

        XCTAssertTrue(result.primaryMuscles.isEmpty)
    }

    // MARK: - Integración con el contenido de la previsualización

    func testPreviewContentAggregatesTheWholeRoutine() throws {
        let press: Exercise = makeExercise("Press militar", primary: [.deltoidAnterior])
        let lateral: Exercise = makeExercise("Elevaciones laterales", primary: [.deltoidLateral])
        let routine: Routine = Routine(
            name: "HOMBRO",
            isTemplate: true,
            exercises: [
                makeAppearance(press, order: 0),
                makeAppearance(lateral, order: 1)
            ]
        )
        context.insert(routine)

        let content: RoutinePreviewContent = RoutinePreviewBuilder.content(
            for: routine,
            sessions: [],
            resolver: RoutineHistoryResolver(routines: [routine]),
            provenance: [:]
        )

        let targets: RoutineMuscleTargets = try XCTUnwrap(content.muscleTargets)
        XCTAssertTrue(targets.isAvailable)
        XCTAssertEqual(Set(targets.primaryMuscles), Set([.deltoidAnterior, .deltoidLateral]))
    }

    func testPreviewContentWithoutProvenanceDoesNotInventMuscles() {
        let bench: Exercise = makeExercise("Press banca", primary: [.chest])
        let routine: Routine = Routine(
            name: "PECHO",
            isTemplate: true,
            exercises: [makeAppearance(bench, order: 0)]
        )
        context.insert(routine)

        let content: RoutinePreviewContent = RoutinePreviewBuilder.content(
            for: routine,
            sessions: [],
            resolver: RoutineHistoryResolver(routines: [routine])
        )

        XCTAssertNil(content.muscleTargets)
    }

    func testBuildingTheTargetsDoesNotWriteToSwiftData() throws {
        let press: Exercise = makeExercise("Press militar", primary: [.deltoidAnterior])
        let routine: Routine = Routine(
            name: "HOMBRO",
            isTemplate: true,
            exercises: [makeAppearance(press, order: 0)]
        )
        context.insert(routine)
        try context.save()

        XCTAssertFalse(context.hasChanges)

        _ = RoutinePreviewBuilder.content(
            for: routine,
            sessions: [],
            resolver: RoutineHistoryResolver(routines: [routine]),
            provenance: [:]
        )

        XCTAssertFalse(context.hasChanges)
    }
}
