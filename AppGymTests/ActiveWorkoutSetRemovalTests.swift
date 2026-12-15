import XCTest
import Foundation
import SwiftData

@testable import AppGym

/// Pruebas de la eliminación de series durante el entrenamiento
/// (UPDATE_AJUSTES_Y_EXPERIENCIA_ENTRENAMIENTO.5.1).
///
/// Todas son deterministas: llaman a funciones síncronas del ViewModel y
/// observan el estado inmediatamente después. No usan `Task.sleep`,
/// `Task.yield`, notificaciones reales ni dependencias del dispositivo.
@MainActor
final class ActiveWorkoutSetRemovalTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private var previousHeartRateSetting: Any?
    private var viewModels: [ActiveWorkoutViewModel] = []

    override func setUpWithError() throws {
        try super.setUpWithError()

        // El ViewModel pide HealthKit al arrancar si la medición está activa.
        previousHeartRateSetting = UserDefaults.standard.object(
            forKey: UserSettingsManager.isHeartRateTrackingEnabledKey
        )
        UserDefaults.standard.set(false, forKey: UserSettingsManager.isHeartRateTrackingEnabledKey)
        ActiveWorkoutStateStore.clear()

        let schema: Schema = Schema(versionedSchema: AppSchemaV9.self)
        container = try ModelContainer(
            for: schema,
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
        context = ModelContext(container)
    }

    override func tearDownWithError() throws {
        // Un descanso en marcha deja una cuenta atrás viva: se pausa.
        for viewModel in viewModels where viewModel.isResting && !viewModel.isRestPaused {
            viewModel.pauseRest()
        }
        viewModels.removeAll()

        ActiveWorkoutStateStore.clear()

        if let previousHeartRateSetting {
            UserDefaults.standard.set(
                previousHeartRateSetting,
                forKey: UserSettingsManager.isHeartRateTrackingEnabledKey
            )
        } else {
            UserDefaults.standard.removeObject(forKey: UserSettingsManager.isHeartRateTrackingEnabledKey)
        }

        context = nil
        container = nil
        try super.tearDownWithError()
    }

    // MARK: - Utilidades

    /// Rutina de un ejercicio con `sets` series. Cada serie recibe un peso y
    /// unas repeticiones distintos para poder demostrar que cada fila conserva
    /// los suyos después de eliminar otra.
    private func makeWorkout(
        sets: Int = 3,
        weight: Double = 40.0,
        reps: Int = 8,
        completedIndices: [Int] = []
    ) throws -> (
        viewModel: ActiveWorkoutViewModel,
        session: WorkoutSession,
        routine: Routine,
        routineExercise: RoutineExercise
    ) {
        let exercise: Exercise = Exercise(
            name: "Press banca",
            muscleGroup: .chest,
            defaultRestCondition: .timer(seconds: 90)
        )
        context.insert(exercise)

        let routineExercise: RoutineExercise = RoutineExercise(
            exercise: exercise,
            defaultSets: sets,
            targetRepsMin: 6,
            targetRepsMax: 12,
            sortOrder: 0,
            defaultWeight: weight,
            restSeconds: 90
        )
        context.insert(routineExercise)

        let routine: Routine = Routine(name: "PUSH", exercises: [routineExercise])
        context.insert(routine)

        let session: WorkoutSession = WorkoutSession(startDate: Date(), routineName: "PUSH")
        context.insert(session)

        try context.save()

        let viewModel: ActiveWorkoutViewModel = ActiveWorkoutViewModel(
            session: session,
            routine: routine,
            modelContext: context
        )
        viewModels.append(viewModel)

        for index in 0..<sets {
            viewModel.updateSetValues(
                for: routineExercise.id,
                setIndex: index,
                weight: weight + Double(index),
                reps: reps + index,
                modelContext: context
            )
        }

        for index in completedIndices where viewModel.activeSets[routineExercise.id]?.indices.contains(index) == true {
            viewModel.toggleSetCompletion(
                for: routineExercise.id,
                setIndex: index,
                modelContext: context
            )
        }

        // El descanso no aporta nada a estas pruebas y deja una cuenta atrás viva.
        if viewModel.isResting && !viewModel.isRestPaused {
            viewModel.pauseRest()
        }

        return (viewModel, session, routine, routineExercise)
    }

    private func sets(
        of workout: (viewModel: ActiveWorkoutViewModel, session: WorkoutSession, routine: Routine, routineExercise: RoutineExercise)
    ) throws -> [ActiveWorkoutViewModel.SetInputState] {
        return try XCTUnwrap(workout.viewModel.activeSets[workout.routineExercise.id])
    }

    private func makeViewModel(session: WorkoutSession, routine: Routine) -> ActiveWorkoutViewModel {
        let viewModel: ActiveWorkoutViewModel = ActiveWorkoutViewModel(
            session: session,
            routine: routine,
            modelContext: context
        )
        viewModels.append(viewModel)
        return viewModel
    }

    // MARK: - Eliminación

    func testRemovingTheFirstSetKeepsTheRemainingValues() throws {
        let workout = try makeWorkout(sets: 3)
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        let result = try sets(of: workout)
        XCTAssertEqual(result.count, 2)
        XCTAssertEqual(result.map(\.weight), [41.0, 42.0])
        XCTAssertEqual(result.map(\.reps), [9, 10])
    }

    func testRemovingAMiddleSetKeepsEachRowWithItsOwnLog() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))

        let result = try sets(of: workout)
        XCTAssertEqual(result.map(\.reps), [8, 10])
        XCTAssertEqual(result.map { $0.existingLog?.reps }, [8, 10])
    }

    func testRemovingTheLastSetKeepsPreviousRows() throws {
        let workout = try makeWorkout(sets: 4)
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[3].id,
            modelContext: context
        ))

        let result = try sets(of: workout)
        XCTAssertEqual(result.count, 3)
        XCTAssertEqual(result.map(\.weight), [40.0, 41.0, 42.0])
    }

    func testTheOnlySetOfAnExerciseCannotBeRemoved() throws {
        let workout = try makeWorkout(sets: 1, completedIndices: [0])
        let current = try sets(of: workout)
        let volumeBefore: Double = workout.session.totalVolumeKg

        XCTAssertFalse(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        XCTAssertEqual(try sets(of: workout).count, 1)
        XCTAssertEqual(workout.session.totalVolumeKg, volumeBefore, accuracy: 0.001)
        XCTAssertEqual(workout.session.setsCompleted.count, 1)
    }

    func testRemovingAnIncompleteSetDoesNotChangeVolume() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0])
        let volumeBefore: Double = workout.session.totalVolumeKg
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[2].id,
            modelContext: context
        ))

        XCTAssertEqual(workout.session.totalVolumeKg, volumeBefore, accuracy: 0.001)
        XCTAssertEqual(workout.session.setsCompleted.count, 1)
    }

    func testRemovingACompletedSetRecalculatesTheVolume() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        // 40×8 + 41×9 + 42×10 = 1109
        XCTAssertEqual(workout.session.totalVolumeKg, 1109.0, accuracy: 0.001)
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))

        // Quedan 40×8 y 42×10 = 740.
        XCTAssertEqual(workout.session.totalVolumeKg, 740.0, accuracy: 0.001)
        XCTAssertEqual(workout.session.setsCompleted.count, 2)
    }

    func testRemovingASetKeepsTheUUIDsOfTheRemainingSets() throws {
        let workout = try makeWorkout(sets: 3)
        let current = try sets(of: workout)
        let secondID: UUID = current[1].id
        let thirdID: UUID = current[2].id

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        XCTAssertEqual(try sets(of: workout).map(\.id), [secondID, thirdID])
    }

    // MARK: - Renumeración

    func testRemainingSetNumbersAreContiguous() throws {
        let workout = try makeWorkout(sets: 4)
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))

        XCTAssertEqual(try sets(of: workout).map(\.setNumber), [1, 2, 3])
    }

    func testEachRemainingRowKeepsItsOwnLog() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        for row in try sets(of: workout) {
            XCTAssertNotNil(row.existingLog)
            XCTAssertEqual(row.existingLog?.setNumber, row.setNumber)
            XCTAssertEqual(row.existingLog?.reps, row.reps)
            XCTAssertEqual(row.existingLog?.weight, row.weight)
        }
    }

    func testSetNumberMatchesTheRowPositionAfterRemoval() throws {
        let workout = try makeWorkout(sets: 4, completedIndices: [0, 2])
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        for (index, row) in try sets(of: workout).enumerated() {
            XCTAssertEqual(row.setNumber, index + 1)
            if let log = row.existingLog {
                XCTAssertEqual(log.setNumber, index + 1)
            }
        }
    }

    func testRestoringTheWorkoutAfterRemovalKeepsEveryCompletedSet() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))

        let restored: ActiveWorkoutViewModel = makeViewModel(
            session: workout.session,
            routine: workout.routine
        )

        let restoredSets = try XCTUnwrap(restored.activeSets[workout.routineExercise.id])
        XCTAssertEqual(restoredSets.count, 2)
        XCTAssertEqual(restoredSets.map(\.setNumber), [1, 2])
        XCTAssertEqual(restoredSets.map(\.reps), [8, 10])
        XCTAssertEqual(restoredSets.filter(\.isCompleted).count, 2)
        XCTAssertEqual(restored.session.totalVolumeKg, 740.0, accuracy: 0.001)
    }

    func testExerciseRecordsUseTheNewSetNumbers() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        let records = WorkoutMetricsCalculator.buildExerciseRecords(for: workout.session)
        let record = try XCTUnwrap(records.first)
        XCTAssertEqual(record.sets.map(\.setNumber), [1, 2])
        XCTAssertEqual(record.sets.map(\.reps), [9, 10])
    }

    // MARK: - Volumen

    func testVolumeAfterRemovalEqualsTheSumOfRemainingLogs() throws {
        let workout = try makeWorkout(sets: 4, completedIndices: [0, 1, 2, 3])
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[2].id,
            modelContext: context
        ))

        let expected: Double = workout.session.setsCompleted
            .filter(\.isCompleted)
            .reduce(0.0) { (total: Double, log: WorkoutSetLog) -> Double in
                return total + log.weight * Double(log.reps)
            }
        XCTAssertEqual(workout.session.totalVolumeKg, expected, accuracy: 0.001)
    }

    func testRemovingTheOnlyCompletedSetLeavesZeroVolume() throws {
        let workout = try makeWorkout(sets: 2, completedIndices: [0])
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        XCTAssertEqual(workout.session.totalVolumeKg, 0.0, accuracy: 0.001)
        XCTAssertTrue(workout.session.setsCompleted.isEmpty)
    }

    func testRemovingAnUnknownSetChangesNothing() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let volumeBefore: Double = workout.session.totalVolumeKg
        let numbersBefore: [Int] = try sets(of: workout).map(\.setNumber)

        XCTAssertFalse(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: UUID(),
            modelContext: context
        ))

        XCTAssertEqual(workout.session.totalVolumeKg, volumeBefore, accuracy: 0.001)
        XCTAssertEqual(try sets(of: workout).map(\.setNumber), numbersBefore)
        XCTAssertEqual(workout.session.setsCompleted.count, 3)
    }

    func testVolumeRecalculationIsIdempotent() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))
        let afterFirstRemoval: Double = workout.session.totalVolumeKg

        // Un segundo intento con la misma serie no vuelve a restar nada.
        XCTAssertFalse(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        XCTAssertEqual(workout.session.totalVolumeKg, afterFirstRemoval, accuracy: 0.001)
    }

    // MARK: - Rutina habitual

    func testDefaultSetsFollowsTheNewSetCount() throws {
        let workout = try makeWorkout(sets: 3)
        XCTAssertEqual(workout.routineExercise.defaultSets, 3)
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))

        XCTAssertEqual(workout.routineExercise.defaultSets, 2)
    }

    func testHasRoutineChangedDetectsTheRemovedSet() throws {
        let workout = try makeWorkout(sets: 3)
        XCTAssertFalse(workout.viewModel.hasRoutineChanged)
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[2].id,
            modelContext: context
        ))

        XCTAssertTrue(workout.viewModel.hasRoutineChanged)
    }

    func testSavingChangesAtTheEndKeepsTheNewSetCount() throws {
        let workout = try makeWorkout(sets: 3)
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        _ = workout.viewModel.finishWorkoutReplacingRoutine(modelContext: context)

        XCTAssertEqual(workout.routineExercise.defaultSets, 2)
        XCTAssertEqual(workout.routine.exercises.first?.defaultSets, 2)
    }

    func testDiscardingChangesAtTheEndRestoresTheOriginalSetCount() throws {
        let workout = try makeWorkout(sets: 3)
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))
        XCTAssertEqual(workout.routineExercise.defaultSets, 2)

        _ = workout.viewModel.finishWorkoutHistoryOnly(modelContext: context)

        XCTAssertEqual(workout.routineExercise.defaultSets, 3)
    }

    func testAddingASetBackClearsTheRoutineChangeWarning() throws {
        let workout = try makeWorkout(sets: 3)
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))
        XCTAssertTrue(workout.viewModel.hasRoutineChanged)

        XCTAssertTrue(workout.viewModel.addSet(for: workout.routineExercise.id, modelContext: context))

        XCTAssertEqual(workout.routineExercise.defaultSets, 3)
        XCTAssertFalse(workout.viewModel.hasRoutineChanged)
    }

    // MARK: - Seguridad

    func testRemovingTheSameSetTwiceChangesNothing() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)
        let target: UUID = current[1].id

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: target,
            modelContext: context
        ))
        let volumeAfter: Double = workout.session.totalVolumeKg
        let countAfter: Int = try sets(of: workout).count

        XCTAssertFalse(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: target,
            modelContext: context
        ))

        XCTAssertEqual(try sets(of: workout).count, countAfter)
        XCTAssertEqual(workout.session.totalVolumeKg, volumeAfter, accuracy: 0.001)
    }

    func testAFailedSaveRestoresTheSetAndTheVolume() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let volumeBefore: Double = workout.session.totalVolumeKg
        let current = try sets(of: workout)
        workout.viewModel.removalSave = { (_, _) -> Bool in
            return false
        }

        XCTAssertFalse(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))

        let result = try sets(of: workout)
        XCTAssertEqual(result.count, 3)
        XCTAssertEqual(result.map(\.setNumber), [1, 2, 3])
        XCTAssertEqual(workout.session.totalVolumeKg, volumeBefore, accuracy: 0.001)
        XCTAssertEqual(workout.session.setsCompleted.count, 3)
        XCTAssertNotNil(workout.viewModel.saveErrorMessage)
    }

    func testBigPictureRowsFollowTheRemovalWithoutGestures() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[0].id,
            modelContext: context
        ))

        let rows = workout.viewModel.bigPictureSetRows()
        XCTAssertEqual(rows.map(\.setNumber), [1, 2])
        // Solo lectura: las marcas de la sesión siguen siendo las de sus series.
        XCTAssertNotNil(rows[0].currentText)
        XCTAssertNotNil(rows[1].currentText)
    }

    func testRemovalDoesNotAlterTheStoredBPMHistory() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1])
        workout.session.bpmSamples = [
            BPMSample(timestamp: Date(timeIntervalSince1970: 1_700_000_000), bpm: 120.0)
        ]
        let current = try sets(of: workout)

        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[2].id,
            modelContext: context
        ))

        XCTAssertEqual(workout.session.bpmSamples.count, 1)
        XCTAssertEqual(workout.session.bpmSamples.first?.bpm, 120.0)
    }

    func testPersistedStateAfterRemovalKeepsTheSurvivingSets() throws {
        let workout = try makeWorkout(sets: 3, completedIndices: [0, 1, 2])
        let current = try sets(of: workout)
        XCTAssertTrue(workout.viewModel.removeSet(
            for: workout.routineExercise.id,
            setID: current[1].id,
            modelContext: context
        ))

        let state = try XCTUnwrap(ActiveWorkoutStateStore.load())
        XCTAssertEqual(state.completedSets.count, 2)
        XCTAssertEqual(state.completedSets.map(\.setNumber).sorted(), [1, 2])
        XCTAssertEqual(state.completedSets.map(\.reps).sorted(), [8, 10])
    }
}
