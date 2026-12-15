import XCTest
import Foundation
import SwiftData

@testable import AppGym

/// Regresiones de PROMPT 12: la apertura normal de AppGym no fusiona,
/// renombra ni elimina ejercicios mediante `ExerciseDuplicateService`.
///
/// Cada prueba ejecuta la secuencia real de arranque (`LaunchTasks.run`) sobre
/// un contenedor propio en memoria. Las claves de `UserDefaults.standard` que
/// usan las tareas de mantenimiento se aíslan y se restauran para no alterar
/// el estado de otras pruebas.
///
/// Validación estática: este archivo se ha revisado, pero en el entorno de
/// trabajo (Windows sin Xcode) no se ha compilado ni ejecutado.
@MainActor
final class AutomaticMergeRemovalTests: XCTestCase {

    /// Claves que escriben las tareas de arranque y la fusión. Se guardan y se
    /// restauran alrededor de cada prueba.
    private static let isolatedKeys: [String] = [
        ExerciseKnowledgeService.migrationFlagKey,
        ExerciseKnowledgeService.deltoidSubdivisionMigrationFlagKey,
        ExerciseKnowledgeService.muscleProvenanceFlagKey,
        ExerciseKnowledgeService.strapsAlignmentFlagKey,
        MockDataGenerator.extendedCatalogFlagKey,
        MockDataGenerator.cardioAndIsometricCatalogFlagKey,
        MockDataGenerator.routineTableUpdateFlagKey,
        MockDataGenerator.catalogEquipmentAlignmentFlagKey,
        MockDataGenerator.legacyRoutineSourceFlagKey,
        ExerciseDuplicateService.mergeFlagKey
    ]

    private var savedValues: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        savedValues = [:]
        for key in Self.isolatedKeys {
            if let value = UserDefaults.standard.object(forKey: key) {
                savedValues[key] = value
            }
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    override func tearDown() {
        for key in Self.isolatedKeys {
            if let value = savedValues[key] {
                UserDefaults.standard.set(value, forKey: key)
            } else {
                UserDefaults.standard.removeObject(forKey: key)
            }
        }
        savedValues = [:]
        super.tearDown()
    }

    // MARK: - Andamiaje

    private func makeContainer() throws -> ModelContainer {
        let schema: Schema = Schema(versionedSchema: AppSchemaV9.self)
        let configuration: ModelConfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    private func makeContext(_ container: ModelContainer) -> ModelContext {
        let context: ModelContext = ModelContext(container)
        context.autosaveEnabled = false
        return context
    }

    private func makeExercise(name: String) -> Exercise {
        return Exercise(
            name: name,
            muscleGroup: .chest,
            targetRepsMin: 6,
            targetRepsMax: 8,
            primaryMuscles: [.chest],
            secondaryMuscles: [.triceps],
            catalogPrimaryMusclesText: "Pecho",
            catalogSecondaryMusclesText: "Tríceps"
        )
    }

    /// Dos ejercicios con UUID distintos y nombres del mismo movimiento, una
    /// rutina que usa el duplicado y un registro de sesión que lo referencia.
    /// Es el escenario que el arranque anterior fusionaba.
    private func seedDuplicateScenario(in container: ModelContainer) throws -> (keeperID: UUID, duplicateID: UUID) {
        let context: ModelContext = makeContext(container)
        let keeper: Exercise = makeExercise(name: "Press banca")
        let duplicate: Exercise = makeExercise(name: "Bench press")
        context.insert(keeper)
        context.insert(duplicate)

        let routine: Routine = Routine(name: "RUTINA PROPIA", source: .manual)
        context.insert(routine)
        let link: RoutineExercise = RoutineExercise(exercise: duplicate, sortOrder: 0)
        context.insert(link)
        routine.exercises = [link]

        let session: WorkoutSession = WorkoutSession(
            startDate: Date(timeIntervalSince1970: 1_700_000_000),
            endDate: Date(timeIntervalSince1970: 1_700_003_600),
            routineName: "RUTINA PROPIA"
        )
        context.insert(session)
        session.exerciseRecords = [
            WorkoutExerciseRecord(
                id: UUID(),
                exerciseID: duplicate.id,
                exerciseName: "Bench press",
                exerciseStartTime: session.startDate,
                exerciseEndTime: session.startDate.addingTimeInterval(600.0),
                sets: []
            )
        ]

        try context.save()
        return (keeper.id, duplicate.id)
    }

    // MARK: - T-01

    /// La secuencia de arranque no invoca `mergeIfNeeded`: si lo hiciera, la
    /// bandera histórica quedaría marcada aunque no hubiera nada que fusionar.
    func testT01LaunchDoesNotRunTheMerge() throws {
        let container: ModelContainer = try makeContainer()
        _ = try seedDuplicateScenario(in: container)

        LaunchTasks.run(container: container)

        XCTAssertNil(
            UserDefaults.standard.object(forKey: ExerciseDuplicateService.mergeFlagKey),
            "El arranque no puede ejecutar ExerciseDuplicateService.mergeIfNeeded"
        )
    }

    // MARK: - T-02

    /// Dos ejercicios con UUID distintos y el mismo movimiento siguen
    /// existiendo, con su nombre, su rutina y su registro de sesión.
    func testT02LaunchKeepsDuplicatesAndTheirReferences() throws {
        let container: ModelContainer = try makeContainer()
        let ids: (keeperID: UUID, duplicateID: UUID) = try seedDuplicateScenario(in: container)

        LaunchTasks.run(container: container)

        let context: ModelContext = makeContext(container)
        let exercises: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())

        let keeper: Exercise? = exercises.first { (candidate: Exercise) -> Bool in
            return candidate.id == ids.keeperID
        }
        let duplicate: Exercise? = exercises.first { (candidate: Exercise) -> Bool in
            return candidate.id == ids.duplicateID
        }

        XCTAssertNotNil(keeper, "El ejercicio conservado ha desaparecido")
        XCTAssertNotNil(duplicate, "El duplicado se ha eliminado")
        XCTAssertEqual(keeper?.name, "Press banca")
        XCTAssertEqual(duplicate?.name, "Bench press")

        let links: [RoutineExercise] = try context.fetch(FetchDescriptor<RoutineExercise>())
        XCTAssertEqual(links.count, 1)
        XCTAssertEqual(links.first?.exercise?.id, ids.duplicateID, "La referencia de rutina se ha reasignado")

        let sessions: [WorkoutSession] = try context.fetch(FetchDescriptor<WorkoutSession>())
        let records: [WorkoutExerciseRecord] = sessions.first?.exerciseRecords ?? []
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.exerciseID, ids.duplicateID, "El registro de sesión se ha reasignado")
    }

    // MARK: - T-03

    /// Un nombre en inglés que el servicio reescribiría al castellano si se
    /// ejecutara no cambia durante el arranque.
    func testT03LaunchDoesNotRenameAnExercise() throws {
        let container: ModelContainer = try makeContainer()
        let context: ModelContext = makeContext(container)
        let exercise: Exercise = makeExercise(name: "Bench press")
        context.insert(exercise)
        try context.save()

        LaunchTasks.run(container: container)

        let verifyContext: ModelContext = makeContext(container)
        let stored: [Exercise] = try verifyContext.fetch(FetchDescriptor<Exercise>())
        let found: Exercise? = stored.first { (candidate: Exercise) -> Bool in
            return candidate.id == exercise.id
        }
        XCTAssertEqual(found?.name, "Bench press", "El arranque ha renombrado el ejercicio")
    }

    // MARK: - T-04

    /// La bandera histórica no provoca la ejecución automática: con el valor
    /// ya guardado, el arranque no fusiona los duplicados.
    func testT04HistoricalFlagDoesNotGovernLaunch() throws {
        UserDefaults.standard.set(true, forKey: ExerciseDuplicateService.mergeFlagKey)

        let container: ModelContainer = try makeContainer()
        let ids: (keeperID: UUID, duplicateID: UUID) = try seedDuplicateScenario(in: container)

        LaunchTasks.run(container: container)

        let context: ModelContext = makeContext(container)
        let exercises: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertTrue(exercises.contains { $0.id == ids.keeperID })
        XCTAssertTrue(exercises.contains { $0.id == ids.duplicateID })
        XCTAssertTrue(
            UserDefaults.standard.bool(forKey: ExerciseDuplicateService.mergeFlagKey),
            "La bandera conservada no puede cambiar de valor"
        )
    }

    // MARK: - T-06

    /// Las demás tareas de arranque siguen ejecutándose: una instalación vacía
    /// recibe el catálogo completo y la bandera del catálogo ampliado.
    func testT06LaunchStillRunsTheOtherStartupTasks() throws {
        let container: ModelContainer = try makeContainer()

        LaunchTasks.run(container: container)

        let context: ModelContext = makeContext(container)
        let count: Int = try context.fetchCount(FetchDescriptor<Exercise>())
        XCTAssertGreaterThanOrEqual(count, 60, "El arranque no ha sembrado el catálogo")
        XCTAssertTrue(
            UserDefaults.standard.bool(forKey: MockDataGenerator.extendedCatalogFlagKey),
            "El arranque no ha ejecutado el mantenimiento del catálogo"
        )
    }
}
