import XCTest
import Foundation

@testable import AppGym

/// Braquial como músculo propio que cuenta como bíceps en el análisis.
/// Solo funciones puras: la migración y la gráfica necesitan contenedor
/// SwiftData o interfaz y no se ejecutan aquí.
final class BrachialisMuscleTests: XCTestCase {

    // MARK: - Lectura del catálogo

    func testBrachialisTextIsReadAsBrachialisNotBiceps() {
        XCTAssertEqual(ExerciseRules.muscleList(from: "Braquial"), [.brachialis])
        XCTAssertEqual(ExerciseRules.muscleList(from: "Bíceps (Cabeza larga)"), [.biceps])
    }

    func testBrachioradialisAndAnconeusAreIgnoredInCatalog() {
        XCTAssertEqual(ExerciseRules.muscleList(from: "Braquiorradial"), [])
        XCTAssertEqual(ExerciseRules.muscleList(from: "Ancóneo"), [])
    }

    func testStoredRawValueMapsBack() {
        XCTAssertEqual(MuscleGroup.mappedValue(for: "Braquial"), .brachialis)
    }

    // MARK: - Clasificación de los ejercicios del catálogo

    func testCurlWithBrachialisSecondaryKeepsBicepsPrimaryAndBrachialisSecondary() {
        let result = ExerciseRules.catalogMuscles(
            primaryRaw: "Bíceps (Cabeza larga)",
            secondaryRaw: "Braquial"
        )
        XCTAssertEqual(result.primary, [.biceps])
        XCTAssertEqual(result.secondary, [.brachialis])
    }

    func testHammerCurlHasBrachialisAndBicepsPrimaryAndNoSecondary() {
        let result = ExerciseRules.catalogMuscles(
            primaryRaw: "Braquial",
            secondaryRaw: "Braquiorradial, Bíceps"
        )
        XCTAssertEqual(result.primary, [.brachialis, .biceps])
        XCTAssertEqual(result.secondary, [])
    }

    func testBarCurlHasBrachialisSecondaryAndIgnoresBrachioradialis() {
        let result = ExerciseRules.catalogMuscles(
            primaryRaw: "Bíceps",
            secondaryRaw: "Braquial, Braquiorradial"
        )
        XCTAssertEqual(result.primary, [.biceps])
        XCTAssertEqual(result.secondary, [.brachialis])
    }

    func testExercisesWithoutBrachialisKeepNormalRules() {
        let result = ExerciseRules.catalogMuscles(
            primaryRaw: "Pecho (Esternal)",
            secondaryRaw: "Tríceps, Hombro anterior"
        )
        XCTAssertEqual(result.primary, [.chest])
        // El hombro secundario se agrupa bajo su identidad general.
        XCTAssertEqual(result.secondary, [.triceps, .shoulder])
    }

    // MARK: - Identidad de análisis

    func testBrachialisCanBeSecondaryNextToBicepsPrimary() {
        XCTAssertEqual(
            MuscleGroup.normalizedSecondaryList([.brachialis], excluding: [.biceps]),
            [.brachialis]
        )
    }

    func testBrachialisAnalysesAsBiceps() {
        XCTAssertEqual(MuscleGroup.brachialis.anatomicalGroup, .biceps)
        XCTAssertEqual(MuscleGroup.analysisIdentityRawValue(for: "Braquial"), MuscleGroup.biceps.rawValue)
    }

    func testRepresentativesCountBrachialisAndBicepsOnceAndKeepBrachialis() {
        XCTAssertEqual(MuscleGroup.analysisRepresentatives([.brachialis, .biceps]), [.brachialis])
        XCTAssertEqual(MuscleGroup.analysisRepresentatives([.biceps, .brachialis]), [.brachialis])
        XCTAssertEqual(MuscleGroup.analysisRepresentatives([.chest, .triceps]), [.chest, .triceps])
    }

    func testBrachialisHasNoVolumeRowOfItsOwn() {
        XCTAssertFalse(MuscleGroup.progressRows.contains(.brachialis))
        XCTAssertTrue(MuscleGroup.progressRows.contains(.biceps))
    }

    func testBrachialisLightsBicepsRegionOnMaps() {
        XCTAssertEqual(MuscleGroup.brachialis.mapRegion, .biceps)
        XCTAssertEqual(MuscleGroup.triceps.mapRegion, .triceps)
    }

    // MARK: - Copias de seguridad

    func testBackupWritesBicepsSoOldVersionsDoNotReadPecho() {
        XCTAssertEqual(MuscleGroup.backupMuscleGroupRaw("Braquial"), "Bíceps")
        XCTAssertEqual(MuscleGroup.backupMuscleGroupRaw("Pecho"), "Pecho")
    }

    func testRestoreKeepsBrachialisWhenPrimaryListStartsWithIt() {
        XCTAssertEqual(
            MuscleGroup.restoredMuscleGroup(muscleGroupRaw: "Bíceps", primaryMusclesRaw: "Braquial|Bíceps"),
            .brachialis
        )
    }

    func testRestoreKeepsBicepsWhenItIsTheRealTarget() {
        XCTAssertEqual(
            MuscleGroup.restoredMuscleGroup(muscleGroupRaw: "Bíceps", primaryMusclesRaw: "Bíceps"),
            .biceps
        )
        XCTAssertEqual(
            MuscleGroup.restoredMuscleGroup(muscleGroupRaw: "Bíceps", primaryMusclesRaw: nil),
            .biceps
        )
    }
}
