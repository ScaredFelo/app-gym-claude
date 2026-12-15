import XCTest
import Foundation

@testable import AppGym

// MARK: - Ancla de posición del entrenamiento

/// Verifica la lógica pura que conserva y restaura la tarjeta visible de la
/// lista de ejercicios. No monta SwiftUI: comprueba las reglas del ancla sin
/// depender de mediciones de pantalla.
///
/// Todas las pruebas son deterministas: no hay esperas, ni `Task.yield`, ni
/// relojes. El ancla es un valor y cada paso es una llamada explícita.
final class ActiveWorkoutScrollAnchorTests: XCTestCase {

    private let firstCard: UUID = UUID(uuidString: "A1000000-0000-4000-8000-000000000001")!
    private let secondCard: UUID = UUID(uuidString: "A1000000-0000-4000-8000-000000000002")!
    private let thirdCard: UUID = UUID(uuidString: "A1000000-0000-4000-8000-000000000003")!

    // MARK: Conservación

    func testVisibleCardIdentifierIsKept() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()

        anchor.recordVisibleCard(firstCard)

        XCTAssertEqual(anchor.visibleCardID, firstCard)
        XCTAssertFalse(anchor.hasStoredAnchor)
    }

    func testStoredAnchorIsReturnedExactlyOnce() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(secondCard)
        anchor.captureForBackground()

        XCTAssertTrue(anchor.hasStoredAnchor)
        XCTAssertEqual(anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard]), secondCard)
        XCTAssertFalse(anchor.hasStoredAnchor)
        XCTAssertNil(anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard]))
    }

    func testSecondForegroundReturnDoesNotRestoreAgain() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(firstCard)
        anchor.captureForBackground()

        XCTAssertEqual(anchor.consumeRestorationTarget(availableCardIDs: [firstCard]), firstCard)
        // Una segunda vuelta a primer plano sin una nueva salida no desplaza.
        XCTAssertNil(anchor.consumeRestorationTarget(availableCardIDs: [firstCard]))
    }

    // MARK: Restauración segura

    func testNoTargetWithoutStoredPosition() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()

        XCTAssertNil(anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard]))
    }

    func testAnchorThatNoLongerExistsIsDiscarded() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(secondCard)
        anchor.captureForBackground()

        // El ejercicio anclado se ha eliminado de la rutina durante la sesión.
        XCTAssertNil(anchor.consumeRestorationTarget(availableCardIDs: [firstCard, thirdCard]))
        XCTAssertFalse(anchor.hasStoredAnchor)
        // Y no se inventa un destino en un segundo intento.
        XCTAssertNil(anchor.consumeRestorationTarget(availableCardIDs: [firstCard, thirdCard]))
    }

    func testForegroundReturnRestoresSavedCardAfterListReset() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(secondCard)
        anchor.captureForBackground()

        // La lista se ha recolocado en otra tarjeta (o en la parte superior).
        anchor.recordVisibleCard(thirdCard)

        XCTAssertEqual(
            anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard, thirdCard]),
            secondCard
        )

        anchor.confirmRestoration(secondCard)
        XCTAssertEqual(anchor.visibleCardID, secondCard)
    }

    // MARK: Persistencia entre las dos capturas de la salida

    /// Una segunda captura sin tarjeta visible no puede borrar el ancla válida
    /// de la primera. Reproduce la secuencia real: `.inactive` con el ejercicio
    /// B en pantalla y `.background` cuando la lista ya no informa de ninguna
    /// tarjeta.
    func testNilCaptureDoesNotOverwritePreviouslyCapturedAnchor() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()

        // 1-3. El usuario está en el ejercicio B y la app pasa a `.inactive`.
        anchor.recordVisibleCard(secondCard)
        anchor.captureForBackground()
        XCTAssertTrue(anchor.hasStoredAnchor)

        // 4-5. Segunda salida (`.background`) sin tarjeta visible.
        anchor.recordVisibleCard(nil)
        anchor.captureForBackground()

        // 6-8. La vuelta a primer plano sigue teniendo el ejercicio B.
        XCTAssertTrue(anchor.hasStoredAnchor)
        XCTAssertEqual(
            anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard, thirdCard]),
            secondCard
        )

        // 9. La restauración sigue siendo de un solo uso.
        XCTAssertNil(
            anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard, thirdCard])
        )
    }

    // MARK: Sin dependencia de BPM, banner ni HUD

    func testSensorUpdatesDoNotChangeTheAnchor() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(secondCard)
        anchor.captureForBackground()

        // Cada lectura de BPM puede reevaluar la vista y volver a informar de la
        // misma tarjeta: el ancla no cambia ni se consume.
        for _ in 0..<20 {
            anchor.recordVisibleCard(secondCard)
        }

        XCTAssertEqual(anchor.visibleCardID, secondCard)
        XCTAssertTrue(anchor.hasStoredAnchor)
        XCTAssertEqual(anchor.consumeRestorationTarget(availableCardIDs: [secondCard]), secondCard)
    }

    func testBannerVisibilityDoesNotMoveTheAnchor() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(firstCard)

        // El diagnóstico del sensor aparece y desaparece: no toca el ancla.
        for _ in 0..<5 {
            anchor.recordVisibleCard(firstCard)
        }

        anchor.captureForBackground()
        XCTAssertEqual(anchor.consumeRestorationTarget(availableCardIDs: [firstCard]), firstCard)
    }

    func testHUDHeightChangeDoesNotAlterScrollState() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(secondCard)

        // Empezar y terminar un descanso cambia la altura del HUD; la posición
        // lógica no cambia y no hay ancla hasta abandonar la escena.
        XCTAssertFalse(anchor.hasStoredAnchor)
        XCTAssertNil(anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard]))

        anchor.captureForBackground()
        XCTAssertEqual(anchor.consumeRestorationTarget(availableCardIDs: [firstCard, secondCard]), secondCard)
    }

    // MARK: Estructura

    func testReorderedExercisesKeepTheAnchorUsable() {
        var anchor: ActiveWorkoutScrollAnchor = ActiveWorkoutScrollAnchor()
        anchor.recordVisibleCard(secondCard)
        anchor.captureForBackground()

        // Los ejercicios se han reordenado: el identificador sigue siendo válido
        // aunque el índice de la fila ya no coincida.
        XCTAssertEqual(
            anchor.consumeRestorationTarget(availableCardIDs: [thirdCard, secondCard, firstCard]),
            secondCard
        )
    }
}

// MARK: - Persistencia del ancla en el estado del entrenamiento

/// Verifica que la tarjeta visible se guarda en `PersistedWorkoutState`
/// asociada a su sesión y se recupera solo para esa sesión.
///
/// Las pruebas son deterministas: no hay esperas ni relojes. Cada paso es una
/// llamada explícita al almacén y el estado se borra antes y después.
final class ActiveWorkoutScrollAnchorPersistenceTests: XCTestCase {

    private let sessionA: UUID = UUID(uuidString: "A2000000-0000-4000-8000-000000000001")!
    private let sessionB: UUID = UUID(uuidString: "A2000000-0000-4000-8000-000000000002")!
    private let routineID: UUID = UUID(uuidString: "A2000000-0000-4000-8000-000000000010")!
    private let firstCard: UUID = UUID(uuidString: "A2000000-0000-4000-8000-000000000021")!
    private let secondCard: UUID = UUID(uuidString: "A2000000-0000-4000-8000-000000000022")!

    override func setUp() {
        super.setUp()
        ActiveWorkoutStateStore.clear()
    }

    override func tearDown() {
        ActiveWorkoutStateStore.clear()
        super.tearDown()
    }

    private func makeState(sessionID: UUID, cardID: UUID? = nil) -> PersistedWorkoutState {
        return PersistedWorkoutState(
            activeWorkoutID: sessionID,
            routineID: routineID,
            workoutStartDate: Date(timeIntervalSince1970: 1_000),
            completedSets: [],
            restTimerEndDate: nil,
            timerStartDate: nil,
            totalRestSeconds: 0,
            restTimeRemaining: 0,
            isResting: false,
            isRestPaused: false,
            isRestTimerActive: false,
            isTimerMinimized: false,
            restCondition: nil,
            restTargetBpm: nil,
            currentExerciseName: "",
            currentRestModeTitle: "",
            restingSetNumber: 0,
            restingTotalSets: 0,
            updatedAt: Date(timeIntervalSince1970: 1_100),
            scrollAnchorCardID: cardID
        )
    }

    func testAnchorIsSavedAndRecoveredForTheSameSession() {
        ActiveWorkoutStateStore.save(makeState(sessionID: sessionA))

        ActiveWorkoutStateStore.saveScrollAnchor(firstCard, sessionID: sessionA)

        XCTAssertEqual(ActiveWorkoutStateStore.scrollAnchor(forSession: sessionA), firstCard)
        // El resto del estado sigue disponible para reanudar el entrenamiento.
        XCTAssertEqual(ActiveWorkoutStateStore.load()?.activeWorkoutID, sessionA)
    }

    func testAnchorIsNotRecoveredForAnotherSession() {
        ActiveWorkoutStateStore.save(makeState(sessionID: sessionA, cardID: firstCard))

        XCTAssertNil(ActiveWorkoutStateStore.scrollAnchor(forSession: sessionB))

        // Tampoco se puede escribir el ancla de otra sesión en este estado.
        ActiveWorkoutStateStore.saveScrollAnchor(secondCard, sessionID: sessionB)
        XCTAssertEqual(ActiveWorkoutStateStore.scrollAnchor(forSession: sessionA), firstCard)
    }

    func testNewVisibleCardOverwritesTheStoredAnchor() {
        ActiveWorkoutStateStore.save(makeState(sessionID: sessionA))

        ActiveWorkoutStateStore.saveScrollAnchor(firstCard, sessionID: sessionA)
        ActiveWorkoutStateStore.saveScrollAnchor(secondCard, sessionID: sessionA)

        XCTAssertEqual(ActiveWorkoutStateStore.scrollAnchor(forSession: sessionA), secondCard)
    }

    func testClearedAnchorIsNotRecovered() {
        ActiveWorkoutStateStore.save(makeState(sessionID: sessionA, cardID: secondCard))

        ActiveWorkoutStateStore.clearScrollAnchor(forSession: sessionA)

        XCTAssertNil(ActiveWorkoutStateStore.scrollAnchor(forSession: sessionA))
        // Limpiar el ancla no descarta el entrenamiento guardado.
        XCTAssertEqual(ActiveWorkoutStateStore.load()?.activeWorkoutID, sessionA)
    }
}
