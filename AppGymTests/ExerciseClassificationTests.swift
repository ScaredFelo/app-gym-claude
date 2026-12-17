import XCTest
import Foundation
import SwiftData

@testable import AppGym

/// Pruebas de la clasificación obligatoria compuesto / aislamiento.
///
/// Cubren la regla de reconocimiento (catálogo, app o usuario), el barrido de
/// arranque sobre un contenedor en memoria con el esquema V11 y la protección
/// de contenedores antiguos que no tienen la tabla de marcas.
///
/// Estado: escritas en revisión estática. No se han compilado ni ejecutado en
/// este entorno (Linux, sin Xcode).
@MainActor
final class ExerciseClassificationTests: XCTestCase {

    // MARK: - Ayudas

    private func makeContainer() throws -> ModelContainer {
        return try ModelContainer(
            for: Schema(versionedSchema: AppSchemaV11.self),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    private func makeLegacyContainer() throws -> ModelContainer {
        return try ModelContainer(
            for: Schema(versionedSchema: AppSchemaV9.self),
            configurations: [ModelConfiguration(isStoredInMemoryOnly: true)]
        )
    }

    private func makeExercise(name: String, isCompound: Bool) -> Exercise {
        return Exercise(
            name: name,
            muscleGroup: .chest,
            equipmentType: .dumbbell,
            isCompound: isCompound
        )
    }

    // MARK: - Regla de reconocimiento

    func testCatalogExerciseIsRecognizedWithCatalogType() {
        XCTAssertEqual(
            ExerciseClassificationService.knownSource(forName: "Jalón al pecho"),
            .catalog(isCompound: true)
        )
        XCTAssertEqual(
            ExerciseClassificationService.knownSource(forName: "Abduccion en maquina"),
            .catalog(isCompound: false)
        )
    }

    func testRecognitionIgnoresCaseAndAccents() {
        XCTAssertEqual(
            ExerciseClassificationService.knownSource(forName: "  jalon AL pecho "),
            .catalog(isCompound: true)
        )
    }

    func testSeededNonCatalogExerciseKeepsItsTypeAsOfficial() {
        XCTAssertEqual(
            ExerciseClassificationService.knownSource(forName: "Plancha frontal"),
            .official
        )
    }

    func testUserExerciseIsNotRecognized() {
        XCTAssertNil(ExerciseClassificationService.knownSource(forName: "Mi remo casero inventado"))
        XCTAssertFalse(ExerciseClassificationService.legacyIsClassified(name: "Mi remo casero inventado"))
    }

    func testEmptyNameIsNotRecognized() {
        XCTAssertNil(ExerciseClassificationService.knownSource(forName: "   "))
    }

    func testCatalogTypeParsing() {
        XCTAssertTrue(ExerciseClassificationService.isCompoundType("Complejo"))
        XCTAssertFalse(ExerciseClassificationService.isCompoundType("Aislamiento"))
    }

    // MARK: - Barrido de arranque

    func testSweepClassifiesCatalogAndSeedsAndLeavesUserExercisesPending() throws {
        let container: ModelContainer = try makeContainer()
        let context: ModelContext = container.mainContext

        // Tipo del catálogo distinto del guardado: debe corregirse.
        let catalog: Exercise = makeExercise(name: "Jalón al pecho", isCompound: false)
        // Ejercicio de la app: conserva su tipo.
        let seeded: Exercise = makeExercise(name: "Plancha frontal", isCompound: false)
        // Ejercicio del usuario: queda pendiente y no cambia.
        let user: Exercise = makeExercise(name: "Mi remo casero inventado", isCompound: true)
        context.insert(catalog)
        context.insert(seeded)
        context.insert(user)
        try context.save()

        ExerciseClassificationService.runIfNeeded(context: context)

        XCTAssertTrue(try ExerciseClassificationMark.isClassified(exerciseID: catalog.id, in: context))
        XCTAssertTrue(try ExerciseClassificationMark.isClassified(exerciseID: seeded.id, in: context))
        XCTAssertFalse(try ExerciseClassificationMark.isClassified(exerciseID: user.id, in: context))
        XCTAssertTrue(catalog.isCompound, "El tipo del catálogo debe prevalecer")
        XCTAssertFalse(seeded.isCompound, "Un ejercicio de la app conserva su tipo")
        XCTAssertTrue(user.isCompound, "Un ejercicio del usuario no se toca")
    }

    func testSweepIsIdempotent() throws {
        let container: ModelContainer = try makeContainer()
        let context: ModelContext = container.mainContext
        let catalog: Exercise = makeExercise(name: "Curl predicador", isCompound: true)
        context.insert(catalog)
        try context.save()

        ExerciseClassificationService.runIfNeeded(context: context)
        ExerciseClassificationService.runIfNeeded(context: context)

        let rows: [ExerciseClassificationMark] = try context.fetch(FetchDescriptor<ExerciseClassificationMark>())
        XCTAssertEqual(rows.count, 1, "Una segunda pasada no debe duplicar marcas")
        XCTAssertFalse(catalog.isCompound, "Curl predicador es de aislamiento en el catálogo")
    }

    func testSweepRemovesMarksOfDeletedExercises() throws {
        let container: ModelContainer = try makeContainer()
        let context: ModelContext = container.mainContext
        let orphanID: UUID = UUID()
        context.insert(ExerciseClassificationMark(exerciseID: orphanID))
        try context.save()

        ExerciseClassificationService.runIfNeeded(context: context)

        XCTAssertFalse(try ExerciseClassificationMark.isClassified(exerciseID: orphanID, in: context))
    }

    func testSweepKeepsUUIDs() throws {
        let container: ModelContainer = try makeContainer()
        let context: ModelContext = container.mainContext
        let catalog: Exercise = makeExercise(name: "Pushdowns", isCompound: true)
        let originalID: UUID = catalog.id
        context.insert(catalog)
        try context.save()

        ExerciseClassificationService.runIfNeeded(context: context)

        XCTAssertEqual(catalog.id, originalID)
    }

    // MARK: - Contenedores antiguos

    func testLegacyContainerWithoutTableReadsAsUnknownAndDoesNotCrash() throws {
        let container: ModelContainer = try makeLegacyContainer()
        let context: ModelContext = container.mainContext

        XCTAssertFalse(ExerciseClassificationMark.isAvailable(in: context))
        XCTAssertNil(try ExerciseClassificationMark.classifiedIDs(in: context))
        XCTAssertFalse(try ExerciseClassificationMark.isClassified(exerciseID: UUID(), in: context))

        // Escribir en una tabla inexistente no debe hacer nada.
        try ExerciseClassificationMark.setClassified(true, exerciseID: UUID(), in: context)
    }

    func testCurrentContainerReportsTableAvailable() throws {
        let container: ModelContainer = try makeContainer()
        XCTAssertTrue(ExerciseClassificationMark.isAvailable(in: container.mainContext))
    }

    // MARK: - Escritura de la marca

    func testSetClassifiedAddsAndRemovesMarkOnce() throws {
        let container: ModelContainer = try makeContainer()
        let context: ModelContext = container.mainContext
        let id: UUID = UUID()

        try ExerciseClassificationMark.setClassified(true, exerciseID: id, in: context)
        try ExerciseClassificationMark.setClassified(true, exerciseID: id, in: context)
        XCTAssertEqual(try context.fetch(FetchDescriptor<ExerciseClassificationMark>()).count, 1)

        try ExerciseClassificationMark.setClassified(false, exerciseID: id, in: context)
        XCTAssertFalse(try ExerciseClassificationMark.isClassified(exerciseID: id, in: context))
    }
}
