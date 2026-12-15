import XCTest
import Foundation
import SwiftData
import UniformTypeIdentifiers

@testable import AppGym

/// Pruebas de Ajustes → Compartir rutina → Importar rutina o split.
///
/// Cubren:
/// - la revisión por UUID para no duplicar ejercicios;
/// - la carpeta «Importaciones» para las rutinas individuales;
/// - el reconocimiento de archivos `.json` por su contenido;
/// - que desde Ajustes no se ofrezca sustituir la organización;
/// - que las rutinas personales protegidas no se modifiquen.
@MainActor
final class SharedFileImportTests: XCTestCase {

    // MARK: - 1. Revisión por UUID de los ejercicios

    func testSharedRoutineIncludesExerciseUUID() throws {
        let context: ModelContext = try makeContext()
        let exercise: Exercise = Exercise(name: "Press banca", muscleGroup: .chest, equipmentType: .olympicBar)
        let routine: Routine = try makeRoutine(named: "Empuje", exercises: [exercise], in: context)

        let shared: RoutineShareRoutine = RoutineShareService.sharedRoutine(for: routine)

        XCTAssertEqual(shared.exercises.first?.exerciseID, exercise.id)
    }

    func testSameUUIDReusesExerciseEvenWithDifferentName() throws {
        let context: ModelContext = try makeContext()
        let existing: Exercise = Exercise(name: "Press banca plano", muscleGroup: .chest, equipmentType: .olympicBar)
        context.insert(existing)
        try context.save()

        let payload: RoutineSharePayload = makeRoutinePayload(
            exercises: [sharedExercise(name: "Otro nombre", order: 0, exerciseID: existing.id)]
        )
        let routine: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: payload),
            into: context
        )

        XCTAssertEqual(routine.exercises.first?.exercise?.id, existing.id)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 1)
        // El ejercicio local no se modifica.
        XCTAssertEqual(existing.name, "Press banca plano")
    }

    func testUnknownUUIDFallsBackToNameMatching() throws {
        let context: ModelContext = try makeContext()
        let existing: Exercise = Exercise(name: "Press banca", muscleGroup: .chest, equipmentType: .olympicBar)
        context.insert(existing)
        try context.save()

        let payload: RoutineSharePayload = makeRoutinePayload(
            exercises: [sharedExercise(name: "Press banca", order: 0, exerciseID: UUID())]
        )
        let routine: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: payload),
            into: context
        )

        XCTAssertEqual(routine.exercises.first?.exercise?.id, existing.id)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 1)
    }

    func testNewExerciseKeepsFileUUIDAndSecondImportDoesNotDuplicate() throws {
        let context: ModelContext = try makeContext()
        let sharedID: UUID = UUID()
        let payload: RoutineSharePayload = makeRoutinePayload(
            exercises: [sharedExercise(name: "Remo Kroc", order: 0, exerciseID: sharedID)]
        )

        let first: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: payload),
            into: context
        )
        let second: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: payload),
            into: context
        )

        XCTAssertEqual(first.exercises.first?.exercise?.id, sharedID)
        XCTAssertEqual(second.exercises.first?.exercise?.id, sharedID)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 1)
    }

    func testSameUUIDTwiceInOneSplitCreatesASingleExercise() throws {
        let context: ModelContext = try makeContext()
        let sharedID: UUID = UUID()
        let payload: RoutineSplitPayload = makeSplitPayload(
            name: "PPL",
            routines: [
                makeSharedRoutine(name: "PUSH", exercises: [sharedExercise(name: "Fondos", order: 0, exerciseID: sharedID)]),
                makeSharedRoutine(name: "UPPER", exercises: [sharedExercise(name: "Fondos", order: 0, exerciseID: sharedID)])
            ]
        )

        _ = try SplitImportService.importSplit(
            SplitImportRequest(payload: payload),
            mode: .newFolder(name: "PPL"),
            into: context
        )

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 1)
    }

    func testLegacyFileWithoutExerciseUUIDStillImports() throws {
        let raw: String = """
        {"format":"appgym.routine","version":1,"exportedAt":"2023-11-14T22:13:20Z",
         "routine":{"id":"\(UUID().uuidString)","name":"Antigua","source":"manual","exercises":[
           {"name":"Press banca","muscleGroupRaw":"\(MuscleGroup.chest.rawValue)",
            "equipmentTypeRaw":"\(EquipmentType.olympicBar.rawValue)","requiresStraps":false,
            "trackingModeRaw":"reps","targetRepsMin":6,"targetRepsMax":8,"defaultRestSeconds":90,
            "sets":4,"repsMin":6,"repsMax":8,"restSeconds":120,"targetWeight":40,"notes":"","sortOrder":0}]}}
        """

        let payload: RoutineSharePayload = try RoutineImportService.decode(data: Data(raw.utf8))
        try RoutineImportService.validate(payload)

        XCTAssertNil(payload.routine.exercises.first?.exerciseID)

        let context: ModelContext = try makeContext()
        let routine: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: payload),
            into: context
        )
        XCTAssertEqual(routine.exercises.count, 1)
    }

    // MARK: - 2. Carpeta «Importaciones»

    func testImportedRoutineGoesToNewImportsFolder() throws {
        let context: ModelContext = try makeContext()

        let routine: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: makeRoutinePayload(name: "Empuje")),
            into: context,
            folderName: RoutineImportService.importsFolderName
        )

        let folders: [RoutineFolder] = try context.fetch(FetchDescriptor<RoutineFolder>())
        XCTAssertEqual(folders.count, 1)
        XCTAssertEqual(folders.first?.name, "Importaciones")
        XCTAssertEqual(folders.first?.routineIDs, [routine.id])
    }

    func testSecondRoutineReusesExistingImportsFolderIgnoringCase() throws {
        let context: ModelContext = try makeContext()
        let existing: RoutineFolder = try RoutineFolderService.createFolder(
            named: "importaciones",
            existingFolders: [],
            context: context
        )

        let first: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: makeRoutinePayload(name: "Empuje")),
            into: context,
            folderName: RoutineImportService.importsFolderName
        )
        let second: Routine = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: makeRoutinePayload(name: "Tirón")),
            into: context,
            folderName: RoutineImportService.importsFolderName
        )

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineFolder>()), 1)
        XCTAssertEqual(existing.routineIDs, [first.id, second.id])
        XCTAssertLessThan(first.sortOrder, second.sortOrder)
    }

    func testFailedImportLeavesNoFolderNorRoutine() throws {
        let context: ModelContext = try makeContext()

        XCTAssertThrowsError(
            try RoutineImportService.importRoutine(
                RoutineImportRequest(payload: makeRoutinePayload(name: "Empuje")),
                into: context,
                folderName: RoutineImportService.importsFolderName,
                simulatePersistenceFailure: true
            )
        )

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineFolder>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Routine>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Exercise>()), 0)
    }

    func testImportWithoutFolderNameKeepsRoutineLoose() throws {
        let context: ModelContext = try makeContext()

        _ = try RoutineImportService.importRoutine(
            RoutineImportRequest(payload: makeRoutinePayload(name: "Empuje")),
            into: context
        )

        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineFolder>()), 0)
    }

    // MARK: - 3. Archivos .json

    func testJSONWithRoutineFormatIsRecognizedAsRoutine() throws {
        let data: Data = try encode(makeRoutinePayload(name: "Empuje"))

        let content: SharedFileImportContent = try SharedFileImportService.content(
            from: data,
            allowsOrganizationReplacement: false
        )

        guard case .routine(let request) = content else {
            return XCTFail("Se esperaba una rutina")
        }
        XCTAssertEqual(request.routineName, "Empuje")
    }

    func testJSONWithSplitFormatIsRecognizedAsSplitWithoutReplacement() throws {
        let data: Data = try encode(makeSplitPayload(name: "PPL/UL"))

        let content: SharedFileImportContent = try SharedFileImportService.content(
            from: data,
            allowsOrganizationReplacement: false
        )

        guard case .split(let request) = content else {
            return XCTFail("Se esperaba un split")
        }
        XCTAssertEqual(request.splitName, "PPL/UL")
        XCTAssertFalse(request.allowsOrganizationReplacement)
    }

    func testBackupJSONIsRejectedWithItsOwnMessage() {
        let raw: String = #"{"version":3,"exportDate":"2026-01-01T00:00:00Z","routines":[],"sessions":[],"settings":{}}"#

        XCTAssertThrowsError(
            try SharedFileImportService.content(from: Data(raw.utf8), allowsOrganizationReplacement: false)
        ) { error in
            XCTAssertEqual(error as? SharedFileImportError, .backupFile)
        }
    }

    func testUnknownJSONIsRejected() {
        for raw in [#"{"hola":1}"#, #"[1,2,3]"#, "esto no es json", #"{"format":"otra.app"}"#] {
            XCTAssertThrowsError(
                try SharedFileImportService.content(from: Data(raw.utf8), allowsOrganizationReplacement: false)
            ) { error in
                XCTAssertEqual(error as? SharedFileImportError, .notAnAppGymFile, raw)
            }
        }
    }

    func testInvalidRoutineInsideJSONKeepsTheDetailedError() throws {
        var payload: RoutineSharePayload = makeRoutinePayload()
        payload.version = 2

        XCTAssertThrowsError(
            try SharedFileImportService.content(from: try encode(payload), allowsOrganizationReplacement: false)
        ) { error in
            XCTAssertEqual(error as? RoutineImportError, .unsupportedVersion(2))
        }
    }

    func testJSONFileOnDiskIsReadAndRecognized() throws {
        let url: URL = try write(try encode(makeSplitPayload(name: "PPL/UL")), fileName: "PPL-UL.json")
        defer { removeDirectory(of: url) }

        XCTAssertTrue(SharedFileImportService.isJSONFile(url))

        let content: SharedFileImportContent = try SharedFileImportService.makeRequest(
            fromJSONFileAt: url,
            allowsOrganizationReplacement: true
        )
        guard case .split(let request) = content else {
            return XCTFail("Se esperaba un split")
        }
        XCTAssertTrue(request.allowsOrganizationReplacement)
    }

    func testPickerOffersJSONAndAppGymTypes() {
        let identifiers: [String] = SharedFileImportService.allowedContentTypes.map(\.identifier)

        XCTAssertTrue(identifiers.contains(UTType.json.identifier))
        XCTAssertTrue(identifiers.contains(RoutineImportService.typeIdentifier))
        XCTAssertTrue(identifiers.contains(SplitImportService.documentType.identifier))
        XCTAssertEqual(SettingsFileImportPurpose.backup.allowedContentTypes, [.json])
    }

    // MARK: - 4. Coordinador

    func testSettingsSplitDoesNotAllowOrganizationReplacement() throws {
        let coordinator: RoutineImportCoordinator = RoutineImportCoordinator()
        let url: URL = try write(try encode(makeSplitPayload(name: "PPL/UL")), fileName: "PPL-UL.json")
        defer { removeDirectory(of: url) }

        coordinator.receive(url, origin: .settings)
        coordinator.waitForPendingImport()

        let request: SplitImportRequest = try XCTUnwrap(coordinator.pendingSplit)
        XCTAssertFalse(request.allowsOrganizationReplacement)

        // Aunque se llamara por error, no se archiva nada.
        let context: ModelContext = try makeContext()
        let active: Routine = try makeRoutine(named: "Mi rutina", exercises: [], in: context)
        coordinator.replaceOrganizationWithSplit(in: context)

        XCTAssertNotNil(coordinator.pendingSplit)
        XCTAssertFalse(active.isArchived)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineFolder>()), 0)
    }

    func testExternalSplitStillAllowsOrganizationReplacement() throws {
        let coordinator: RoutineImportCoordinator = RoutineImportCoordinator()
        let url: URL = try write(try encode(makeSplitPayload(name: "PPL/UL")), fileName: "PPL-UL.appgymsplit")
        defer { removeDirectory(of: url) }

        coordinator.receive(url)
        coordinator.waitForPendingImport()

        XCTAssertEqual(coordinator.pendingSplit?.allowsOrganizationReplacement, true)
    }

    func testConfirmedRoutineIsRevealedInsideImportsFolder() throws {
        let coordinator: RoutineImportCoordinator = RoutineImportCoordinator()
        let url: URL = try write(try encode(makeRoutinePayload(name: "Empuje")), fileName: "Empuje.json")
        defer { removeDirectory(of: url) }

        coordinator.receive(url, origin: .settings)
        coordinator.waitForPendingImport()
        XCTAssertEqual(coordinator.pendingRequest?.routineName, "Empuje")

        let context: ModelContext = try makeContext()
        coordinator.confirm(in: context)

        let folders: [RoutineFolder] = try context.fetch(FetchDescriptor<RoutineFolder>())
        XCTAssertEqual(folders.count, 1)
        XCTAssertEqual(folders.first?.name, RoutineImportService.importsFolderName)
        XCTAssertEqual(coordinator.folderToReveal, folders.first?.id)
        XCTAssertTrue(coordinator.revealRoutines)
    }

    func testUnsupportedFileFromSettingsShowsAClearMessage() throws {
        let coordinator: RoutineImportCoordinator = RoutineImportCoordinator()
        let url: URL = try write(Data("hola".utf8), fileName: "notas.txt")
        defer { removeDirectory(of: url) }

        coordinator.receive(url, origin: .settings)

        XCTAssertEqual(coordinator.notice?.kind, .failure)
        XCTAssertEqual(coordinator.notice?.message, SharedFileImportError.unsupportedFileType.errorDescription)
    }

    // MARK: - 5. Protecciones

    func testProtectedRoutinesAreNeverOverwritten() throws {
        let context: ModelContext = try makeContext()
        let protectedIDs: [UUID] = [
            "6F0E1A10-0001-4000-8000-000000000001",
            "6F0E1A10-0002-4000-8000-000000000002",
            "6F0E1A10-0003-4000-8000-000000000003",
            "6F0E1A10-0004-4000-8000-000000000004",
            "6F0E1A10-0005-4000-8000-000000000005"
        ].compactMap(UUID.init(uuidString:))
        let names: [String] = ["PUSH", "PULL", "LEGS", "UPPER", "LOWER"]

        for (index, id) in protectedIDs.enumerated() {
            let routine: Routine = Routine(
                id: id,
                name: names[index],
                isTemplate: true,
                sortOrder: index,
                exercises: [],
                source: .manual
            )
            context.insert(routine)
        }
        try context.save()

        // El archivo trae las mismas identidades: aun así se crean copias nuevas.
        let payload: RoutineSplitPayload = makeSplitPayload(
            name: "PPL/UL",
            routines: zip(protectedIDs, names).map { pair -> RoutineShareRoutine in
                var routine: RoutineShareRoutine = makeSharedRoutine(name: pair.1)
                routine.id = pair.0
                return routine
            }
        )
        let result: SplitImportResult = try SplitImportService.importSplit(
            SplitImportRequest(payload: payload),
            mode: .newFolder(name: "PPL/UL"),
            into: context
        )

        let all: [Routine] = try context.fetch(FetchDescriptor<Routine>())
        for (index, id) in protectedIDs.enumerated() {
            let original: Routine? = all.first { $0.id == id }
            XCTAssertEqual(original?.name, names[index])
            XCTAssertTrue(original?.exercises.isEmpty ?? false)
        }
        XCTAssertTrue(Set(result.routineIDs).isDisjoint(with: Set(protectedIDs)))
        XCTAssertEqual(all.count, 10)
        XCTAssertEqual(result.folderName, "PPL/UL")
    }

    func testShareSectionKeepsItsPosition() {
        XCTAssertEqual(SettingsSection.shareRoutine.code, "RT.09")
        XCTAssertEqual(SettingsSection.organization.code, "RT.05")
    }

    // MARK: - Utilidades

    private func sharedExercise(
        name: String,
        order: Int,
        exerciseID: UUID? = nil
    ) -> RoutineShareExercise {
        return RoutineShareExercise(
            name: name,
            muscleGroupRaw: MuscleGroup.chest.rawValue,
            equipmentTypeRaw: EquipmentType.olympicBar.rawValue,
            requiresStraps: false,
            trackingModeRaw: ExerciseTrackingMode.reps.rawValue,
            targetRepsMin: 6,
            targetRepsMax: 8,
            defaultRestSeconds: 90,
            defaultRestTargetBPM: nil,
            sets: 4,
            repsMin: 6,
            repsMax: 8,
            restSeconds: 120,
            targetWeight: 40.0,
            notes: "",
            sortOrder: order,
            exerciseID: exerciseID
        )
    }

    private func makeSharedRoutine(
        name: String,
        exercises: [RoutineShareExercise]? = nil
    ) -> RoutineShareRoutine {
        return RoutineShareRoutine(
            id: UUID(),
            name: name,
            source: RoutineSource.manual.rawValue,
            exercises: exercises ?? [sharedExercise(name: "Ejercicio de \(name)", order: 0)]
        )
    }

    private func makeRoutinePayload(
        name: String = "Empuje",
        exercises: [RoutineShareExercise]? = nil
    ) -> RoutineSharePayload {
        return RoutineSharePayload(
            format: RoutineSharePayload.formatIdentifier,
            version: RoutineSharePayload.currentVersion,
            exportedAt: Date(timeIntervalSince1970: 1_700_000_000),
            routine: makeSharedRoutine(name: name, exercises: exercises)
        )
    }

    private func makeSplitPayload(
        name: String,
        routines: [RoutineShareRoutine]? = nil
    ) -> RoutineSplitPayload {
        return RoutineSplitPayload(
            format: RoutineSplitPayload.formatIdentifier,
            version: RoutineSplitPayload.currentVersion,
            id: UUID(),
            name: name,
            routines: routines ?? [makeSharedRoutine(name: "PUSH"), makeSharedRoutine(name: "PULL")]
        )
    }

    private func makeRoutine(
        named name: String,
        exercises: [Exercise],
        in context: ModelContext
    ) throws -> Routine {
        let routine: Routine = Routine(
            name: name,
            isTemplate: true,
            sortOrder: 0,
            exercises: [],
            source: .manual
        )
        context.insert(routine)

        var links: [RoutineExercise] = []
        for (index, exercise) in exercises.enumerated() {
            context.insert(exercise)
            let link: RoutineExercise = RoutineExercise(
                exercise: exercise,
                defaultSets: 4,
                targetRepsMin: 6,
                targetRepsMax: 8,
                sortOrder: index,
                defaultWeight: 40.0,
                restSeconds: 120
            )
            context.insert(link)
            links.append(link)
        }
        routine.exercises = links
        try context.save()
        return routine
    }

    private func encode<T: Encodable>(_ value: T) throws -> Data {
        let encoder: JSONEncoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(value)
    }

    private func write(_ data: Data, fileName: String) throws -> URL {
        let directory: URL = FileManager.default.temporaryDirectory
            .appendingPathComponent("SharedFileImportTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        let url: URL = directory.appendingPathComponent(fileName)
        try data.write(to: url, options: .atomic)
        return url
    }

    private func removeDirectory(of url: URL) {
        try? FileManager.default.removeItem(at: url.deletingLastPathComponent())
    }

    private func makeContext() throws -> ModelContext {
        let schema: Schema = Schema(versionedSchema: AppSchemaV6.self)
        let configuration: ModelConfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container: ModelContainer = try ModelContainer(
            for: schema,
            configurations: [configuration]
        )
        return ModelContext(container)
    }
}
