import XCTest
import Foundation

@testable import AppGym

/// Mapa de nombres antiguos de la simplificación de duplicados. Las pruebas que
/// requieren contenedor SwiftData (migración en el arranque) no están aquí: se
/// ejecutan al compilar en CI, no en Windows.
final class ExerciseNameSimplificationTests: XCTestCase {

    func testLegacyNamesResolveToDefinitiveNames() {
        XCTAssertEqual(ExerciseAliasCatalog.definitiveName(forLegacyName: "Jalón al pecho agarre neutro"), "Jalón al pecho")
        XCTAssertEqual(ExerciseAliasCatalog.definitiveName(forLegacyName: "Jalon al pecho"), "Jalón al pecho")
        XCTAssertEqual(ExerciseAliasCatalog.definitiveName(forLegacyName: "Curl femoral sentado"), "Flexion de pierna sentado")
        XCTAssertEqual(ExerciseAliasCatalog.definitiveName(forLegacyName: "Extensión de tríceps en polea con cuerda"), "Pushdowns")
    }

    func testLegacyLookupIgnoresCaseAndAccents() {
        XCTAssertEqual(ExerciseAliasCatalog.definitiveName(forLegacyName: "  jalon AL PECHO "), "Jalón al pecho")
    }

    func testDefinitiveAndUnknownNamesAreNotLegacy() {
        XCTAssertNil(ExerciseAliasCatalog.definitiveName(forLegacyName: "Jalón al pecho"))
        XCTAssertNil(ExerciseAliasCatalog.definitiveName(forLegacyName: "Press banca plano"))
    }

    func testLegacyAndDefinitiveShareCanonicalKey() {
        XCTAssertEqual(
            ExerciseAliasCatalog.canonicalKey(for: "Elevaciones laterales mancuerna"),
            ExerciseAliasCatalog.canonicalKey(for: "Elevaciones laterales con mancuernas")
        )
        XCTAssertEqual(
            ExerciseAliasCatalog.canonicalKey(for: "Remo libre"),
            ExerciseAliasCatalog.canonicalKey(for: "Remo libre con barra")
        )
    }
}
