import XCTest
import Foundation

@testable import AppGym

/// Pruebas puras de F1 + F2 (PROMPT 14).
///
/// No usan SwiftData, ni ModelContext, ni la aplicación. El resolutor recibe
/// candidatos ya preparados y no escribe nada.
///
/// Validación estática: este archivo se ha revisado, pero en el entorno de
/// trabajo (Windows sin Xcode) no se ha compilado ni ejecutado.
final class ExerciseReferenceResolverTests: XCTestCase {

    // MARK: - Andamiaje

    private func reference(
        uuid: UUID? = nil,
        key: String? = nil,
        name: String,
        aliases: [String] = [],
        primaryMuscle: MuscleGroup? = nil,
        exerciseType: ReferenceValue<ReferenceExerciseType> = .unknown,
        equipment: ReferenceValue<EquipmentType> = .unknown,
        grip: ReferenceValue<ReferenceGrip> = .unknown,
        laterality: ReferenceValue<ReferenceLaterality> = .unknown,
        attachment: ReferenceValue<ReferenceAttachment> = .unknown,
        loadingUnit: ReferenceValue<ReferenceLoadingUnit> = .unknown,
        family: ReferenceValue<String> = .unknown
    ) -> ExerciseReference {
        return ExerciseReference(
            uuid: uuid,
            referenceKey: key,
            name: name,
            aliases: aliases,
            primaryMuscle: primaryMuscle,
            signature: VariantSignature(
                movementFamily: family,
                exerciseType: exerciseType,
                equipment: equipment,
                grip: grip,
                attachment: attachment,
                laterality: laterality,
                loadingUnit: loadingUnit
            ),
            source: .exerciseCatalogJSON
        )
    }

    private func candidate(
        id: UUID,
        name: String,
        aliases: [String] = [],
        key: String? = nil,
        primaryMuscle: MuscleGroup? = nil,
        exerciseType: ReferenceValue<ReferenceExerciseType> = .unknown,
        equipment: ReferenceValue<EquipmentType> = .unknown,
        grip: ReferenceValue<ReferenceGrip> = .unknown,
        laterality: ReferenceValue<ReferenceLaterality> = .unknown,
        attachment: ReferenceValue<ReferenceAttachment> = .unknown,
        loadingUnit: ReferenceValue<ReferenceLoadingUnit> = .unknown,
        family: ReferenceValue<String> = .unknown
    ) -> CandidateExercise {
        return CandidateExercise(
            id: id,
            name: name,
            aliases: aliases,
            referenceKey: key,
            primaryMuscle: primaryMuscle,
            signature: VariantSignature(
                movementFamily: family,
                exerciseType: exerciseType,
                equipment: equipment,
                grip: grip,
                attachment: attachment,
                laterality: laterality,
                loadingUnit: loadingUnit
            )
        )
    }

    private func id(_ value: Int) -> UUID {
        return UUID(uuidString: String(format: "D1400000-0000-4000-8000-%012d", value))!
    }

    // MARK: - R-01

    func testR01ExplicitUUIDMatch() {
        let identifier: UUID = id(1)
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(uuid: identifier, name: "Press banca plano"),
            candidates: [candidate(id: identifier, name: "Press banca plano")]
        )

        guard case .uuidMatch(let match) = result else {
            return XCTFail("Se esperaba uuidMatch: \(result)")
        }
        XCTAssertEqual(match.exerciseID, identifier)
        XCTAssertTrue(match.reasons.contains(.uuidEqual))
        XCTAssertFalse(match.hasConflict)
    }

    // MARK: - R-02

    func testR02UUIDMatchWithContradictoryFeatures() {
        let identifier: UUID = id(2)
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                uuid: identifier,
                name: "Press banca plano",
                equipment: .declared(.olympicBar)
            ),
            candidates: [
                candidate(
                    id: identifier,
                    name: "Press banca plano",
                    equipment: .declared(.dumbbell)
                )
            ]
        )

        guard case .uuidMatch(let match) = result else {
            return XCTFail("Se esperaba uuidMatch con conflicto: \(result)")
        }
        XCTAssertTrue(match.hasConflict)
        XCTAssertEqual(match.conflicts.first?.feature, .equipment)
    }

    // MARK: - R-03

    func testR03DifferentUUIDWithSameNameIsOnlyCandidate() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Press banca plano", primaryMuscle: .chest),
            candidates: [
                candidate(
                    id: id(3),
                    name: "Press banca plano",
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate, nunca identidad: \(result)")
        }
        XCTAssertEqual(match.candidateID, id(3))
    }

    // MARK: - R-04

    func testR04AliasMatchIsOnlyCandidate() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Press de banca", primaryMuscle: .chest),
            candidates: [
                candidate(
                    id: id(4),
                    name: "Press banca plano",
                    aliases: ["Press de banca"],
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate por alias: \(result)")
        }
        XCTAssertTrue(match.reasons.contains(.aliasEqual))
    }

    // MARK: - R-05

    /// Una contradicción declarada de equipamiento es un conflicto, tanto si la
    /// comparación empieza por el nombre (R-05) como si empieza por la clave
    /// (R-16). El resultado no depende del camino.
    func testR05BarAgainstDumbbellIsConflict() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Press plano",
                primaryMuscle: .chest,
                equipment: .declared(.dumbbell)
            ),
            candidates: [
                candidate(
                    id: id(5),
                    name: "Press plano",
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .conflict(let match) = result else {
            return XCTFail("Se esperaba conflict por equipamiento: \(result)")
        }
        XCTAssertEqual(match.candidateID, id(5))
        XCTAssertTrue(match.conflicts.contains { $0.feature == .equipment })
    }

    // MARK: - R-06

    /// Mismo criterio que R-05 con otro equipamiento: contradicción declarada →
    /// conflicto.
    func testR06MachineAgainstCableIsConflict() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Aperturas",
                primaryMuscle: .chest,
                equipment: .declared(.selectorizedMachine)
            ),
            candidates: [
                candidate(
                    id: id(6),
                    name: "Aperturas",
                    primaryMuscle: .chest,
                    equipment: .declared(.cable)
                )
            ]
        )

        guard case .conflict(let match) = result else {
            return XCTFail("Se esperaba conflict máquina/polea: \(result)")
        }
        XCTAssertTrue(match.conflicts.contains { $0.feature == .equipment })
    }

    // MARK: - R-07

    /// El agarre es un eje bloqueante: dos valores declarados distintos son una
    /// contradicción, no una variante.
    func testR07PronatedAgainstNeutralIsConflict() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Jalón al pecho",
                primaryMuscle: .lats,
                equipment: .declared(.cable),
                grip: .declared(.pronated)
            ),
            candidates: [
                candidate(
                    id: id(7),
                    name: "Jalón al pecho",
                    primaryMuscle: .lats,
                    equipment: .declared(.cable),
                    grip: .declared(.neutral)
                )
            ]
        )

        guard case .conflict(let match) = result else {
            return XCTFail("Se esperaba conflict por agarre: \(result)")
        }
        XCTAssertTrue(match.conflicts.contains { $0.feature == .grip })
    }

    // MARK: - R-08

    /// La lateralidad también es un eje bloqueante.
    func testR08UnilateralAgainstBilateralIsConflict() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Remo en polea",
                primaryMuscle: .upperBack,
                equipment: .declared(.cable),
                laterality: .declared(.unilateral)
            ),
            candidates: [
                candidate(
                    id: id(8),
                    name: "Remo en polea",
                    primaryMuscle: .upperBack,
                    equipment: .declared(.cable),
                    laterality: .declared(.bilateral)
                )
            ]
        )

        guard case .conflict(let match) = result else {
            return XCTFail("Se esperaba conflict unilateral/bilateral: \(result)")
        }
        XCTAssertTrue(match.conflicts.contains { $0.feature == .laterality })
    }

    // MARK: - R-09

    func testR09UnknownEquipmentNeverProducesIdentity() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Remo libre",
                primaryMuscle: .upperBack,
                equipment: .unknown
            ),
            candidates: [
                candidate(
                    id: id(9),
                    name: "Remo libre",
                    primaryMuscle: .upperBack,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate sin identidad: \(result)")
        }
        XCTAssertTrue(match.missingFeatures.contains(.equipment))
    }

    // MARK: - R-10

    func testR10InferredEquipmentNeverProducesDefinitiveMatch() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Remo libre",
                primaryMuscle: .upperBack,
                equipment: .inferred(.olympicBar)
            ),
            candidates: [
                candidate(
                    id: id(10),
                    name: "Remo libre",
                    primaryMuscle: .upperBack,
                    equipment: .inferred(.olympicBar)
                )
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate, no identidad: \(result)")
        }
        XCTAssertTrue(match.reasons.contains(.inferredFeature))
        XCTAssertTrue(match.missingFeatures.contains(.equipment))
    }

    // MARK: - R-11

    func testR11TwoCompatibleCandidatesAreAmbiguous() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Press banca plano", primaryMuscle: .chest),
            candidates: [
                candidate(id: id(11), name: "Press banca plano", primaryMuscle: .chest),
                candidate(id: id(12), name: "Press banca plano", primaryMuscle: .chest)
            ]
        )

        guard case .ambiguous(let match) = result else {
            return XCTFail("Se esperaba ambiguous: \(result)")
        }
        XCTAssertEqual(match.candidateIDs, [id(11), id(12)])
        XCTAssertTrue(match.reasons.contains(.multipleCandidates))
    }

    // MARK: - R-12

    func testR12UnrelatedCandidatesAreNone() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Sentadilla", primaryMuscle: .quads),
            candidates: [
                candidate(id: id(13), name: "Curl de bíceps", primaryMuscle: .biceps)
            ]
        )

        guard case .none(let match) = result else {
            return XCTFail("Se esperaba none: \(result)")
        }
        XCTAssertEqual(match.evaluatedCandidates, 1)
    }

    // MARK: - R-13

    func testR13ReferenceWithoutDataIsInsufficient() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Ejercicio sin datos"),
            candidates: [
                candidate(id: id(14), name: "Ejercicio sin datos")
            ]
        )

        guard case .insufficientInformation(let match) = result else {
            return XCTFail("Se esperaba insufficientInformation: \(result)")
        }
        XCTAssertFalse(match.missingFeatures.isEmpty)
    }

    // MARK: - R-14

    func testR14SameFamilyDifferentVariant() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Press inclinado con mancuernas",
                primaryMuscle: .chest,
                equipment: .declared(.dumbbell),
                family: .declared("press_inclinado")
            ),
            candidates: [
                candidate(
                    id: id(15),
                    name: "Press inclinado en multipower",
                    primaryMuscle: .chest,
                    equipment: .declared(.smithMachine),
                    family: .declared("press_inclinado")
                )
            ]
        )

        guard case .variant(let match) = result else {
            return XCTFail("Se esperaba variant de la misma familia: \(result)")
        }
        XCTAssertTrue(match.differences.contains { $0.feature == .equipment })
    }

    // MARK: - R-15

    func testR15SameNameWithContradictoryMuscleIsConflict() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Remo", primaryMuscle: .lats),
            candidates: [
                candidate(id: id(16), name: "Remo", primaryMuscle: .quads)
            ]
        )

        guard case .conflict(let conflict) = result else {
            return XCTFail("Se esperaba conflict por músculo: \(result)")
        }
        XCTAssertTrue(conflict.conflicts.contains { $0.feature == .primaryMuscle })
    }

    // MARK: - R-16

    func testR16SameReferenceKeyWithContradictorySignatureIsConflict() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                key: "press_banca",
                name: "Press banca con barra",
                primaryMuscle: .chest,
                equipment: .declared(.olympicBar)
            ),
            candidates: [
                candidate(
                    id: id(17),
                    name: "Press banca",
                    key: "press_banca",
                    primaryMuscle: .chest,
                    equipment: .declared(.dumbbell)
                )
            ]
        )

        guard case .conflict(let conflict) = result else {
            return XCTFail("Se esperaba conflict de firma: \(result)")
        }
        XCTAssertEqual(conflict.candidateID, id(17))
        XCTAssertTrue(conflict.conflicts.contains { $0.feature == .equipment })
    }

    // MARK: - R-17

    func testR17CandidateOrderDoesNotChangeResult() {
        let first: CandidateExercise = candidate(id: id(18), name: "Press banca plano", primaryMuscle: .chest)
        let second: CandidateExercise = candidate(id: id(19), name: "Press banca plano", primaryMuscle: .chest)
        let referenceValue: ExerciseReference = reference(name: "Press banca plano", primaryMuscle: .chest)

        let forward: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: referenceValue,
            candidates: [first, second]
        )
        let reversed: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: referenceValue,
            candidates: [second, first]
        )

        XCTAssertEqual(forward, reversed)
    }

    // MARK: - R-18

    func testR18AliasMatchingSeveralCandidatesIsAmbiguous() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Press banca", primaryMuscle: .chest),
            candidates: [
                candidate(id: id(20), name: "Press plano", aliases: ["Press banca"], primaryMuscle: .chest),
                candidate(id: id(21), name: "Press inclinado", aliases: ["Press banca"], primaryMuscle: .chest)
            ]
        )

        guard case .ambiguous(let match) = result else {
            return XCTFail("Se esperaba ambiguous por alias múltiple: \(result)")
        }
        XCTAssertEqual(match.candidateIDs, [id(20), id(21)])
    }

    // MARK: - R-19

    /// El alias de `Isolateral reverse fly en máquina` apunta a una variante en
    /// polea. Con dos candidatos posibles, el resolutor no elige ninguno.
    func testR19IsolateralReverseFlyIsNotResolvedByAliasAlone() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Isolateral reverse fly en máquina",
                aliases: ["isololateral reverse fly"],
                primaryMuscle: .deltoidPosterior,
                equipment: .declared(.plateLoadedMachine)
            ),
            candidates: [
                candidate(
                    id: id(22),
                    name: "Aperturas inversas en polea",
                    aliases: ["isololateral reverse fly"],
                    primaryMuscle: .deltoidPosterior,
                    equipment: .declared(.cable)
                ),
                candidate(
                    id: id(23),
                    name: "Aperturas inversas en máquina",
                    aliases: ["isolateral reverse fly en maquina"],
                    primaryMuscle: .deltoidPosterior,
                    equipment: .declared(.plateLoadedMachine)
                )
            ]
        )

        guard case .ambiguous(let match) = result else {
            return XCTFail("El caso dudoso no puede resolverse por alias: \(result)")
        }
        XCTAssertEqual(match.candidateIDs, [id(22), id(23)])
    }

    // MARK: - R-20

    /// Un UUID desconocido no se sustituye por el nombre.
    func testR20UnknownUUIDFallsBackToCandidateWithoutInventingIdentity() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                uuid: id(24),
                name: "Press banca plano",
                primaryMuscle: .chest
            ),
            candidates: [
                candidate(
                    id: id(25),
                    name: "Press banca plano",
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate sin identidad inventada: \(result)")
        }
        XCTAssertEqual(match.candidateID, id(25))
        XCTAssertNotEqual(match.candidateID, id(24))
    }

    // MARK: - N-01

    /// El nombre coincide: no puede aparecer como característica ausente.
    func testN01MatchedNameIsNotReportedAsMissing() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Press banca plano",
                primaryMuscle: .chest,
                equipment: .inferred(.olympicBar)
            ),
            candidates: [
                candidate(
                    id: id(30),
                    name: "Press banca plano",
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate: \(result)")
        }
        XCTAssertFalse(match.missingFeatures.contains(.name))
        XCTAssertTrue(match.missingFeatures.contains(.equipment))
    }

    // MARK: - N-02

    /// Sin ninguna otra característica que respalde la coincidencia, el motivo
    /// `.nameOnlyEvidence` explica al llamador de qué evidencia dispone.
    func testN02NameOnlyEvidenceIsFlaggedWhenNothingElseMatches() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Press banca plano", primaryMuscle: .chest),
            candidates: [
                candidate(id: id(31), name: "Press banca plano")
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate: \(result)")
        }
        XCTAssertTrue(match.reasons.contains(.nameOnlyEvidence))
        XCTAssertTrue(match.reasons.contains(.nameEqual))
        XCTAssertFalse(match.missingFeatures.contains(.name))
    }

    func testN02bNameOnlyEvidenceIsAbsentWhenOtherEvidenceMatches() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Press banca plano",
                primaryMuscle: .chest,
                equipment: .declared(.olympicBar)
            ),
            candidates: [
                candidate(
                    id: id(32),
                    name: "Press banca plano",
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .candidate(let match) = result else {
            return XCTFail("Se esperaba candidate: \(result)")
        }
        XCTAssertFalse(match.reasons.contains(.nameOnlyEvidence))
        XCTAssertTrue(match.reasons.contains(.equipmentEqual))
        XCTAssertTrue(match.reasons.contains(.primaryMuscleEqual))
    }

    // MARK: - N-03

    /// El mismo desacuerdo declarado produce el mismo resultado por nombre y por
    /// clave.
    func testN03SameDisagreementIsConflictByBothChannels() {
        let referenceValue: ExerciseReference = reference(
            key: "press_banca",
            name: "Press banca",
            primaryMuscle: .chest,
            equipment: .declared(.dumbbell)
        )

        let byName: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: referenceValue,
            candidates: [
                candidate(
                    id: id(33),
                    name: "Press banca",
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )
        let byKey: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: referenceValue,
            candidates: [
                candidate(
                    id: id(34),
                    name: "Press banca con barra",
                    key: "press_banca",
                    primaryMuscle: .chest,
                    equipment: .declared(.olympicBar)
                )
            ]
        )

        guard case .conflict(let nameConflict) = byName else {
            return XCTFail("El canal de nombre debe devolver conflict: \(byName)")
        }
        guard case .conflict(let keyConflict) = byKey else {
            return XCTFail("El canal de clave debe devolver conflict: \(byKey)")
        }
        XCTAssertEqual(nameConflict.conflicts.first?.feature, .equipment)
        XCTAssertEqual(keyConflict.conflicts.first?.feature, .equipment)
        XCTAssertEqual(
            nameConflict.conflicts.first?.candidateDescription,
            keyConflict.conflicts.first?.candidateDescription
        )
    }

    // MARK: - N-04

    /// La suficiencia depende de la referencia, no de cuántos candidatos haya.
    func testN04InsufficientReferenceStaysInsufficientWithAnyNumberOfCandidates() {
        let referenceValue: ExerciseReference = reference(name: "Ejercicio sin datos")

        let empty: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: referenceValue,
            candidates: []
        )
        let one: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: referenceValue,
            candidates: [candidate(id: id(35), name: "Otro ejercicio")]
        )
        let many: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: referenceValue,
            candidates: [
                candidate(id: id(36), name: "Otro ejercicio"),
                candidate(id: id(37), name: "Ejercicio sin datos")
            ]
        )

        guard case .insufficientInformation = empty else {
            return XCTFail("Sin candidatos debe seguir siendo insuficiente: \(empty)")
        }
        guard case .insufficientInformation = one else {
            return XCTFail("Con un candidato debe seguir siendo insuficiente: \(one)")
        }
        guard case .insufficientInformation = many else {
            return XCTFail("Con varios candidatos debe seguir siendo insuficiente: \(many)")
        }
    }

    func testN04bSufficientReferenceWithoutCandidatesIsNone() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(name: "Sentadilla", primaryMuscle: .quads),
            candidates: []
        )

        guard case .none(let match) = result else {
            return XCTFail("Una referencia evaluable sin candidatos es none: \(result)")
        }
        XCTAssertEqual(match.evaluatedCandidates, 0)
    }

    // MARK: - N-05

    /// La retirada de los ejes muertos no toca los que se comparan: `exerciseType`
    /// no bloquea y una diferencia produce una variante, no un conflicto.
    func testN05ExerciseTypeDifferenceIsVariantNotConflict() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(
                name: "Press banca plano",
                primaryMuscle: .chest,
                exerciseType: .declared(.isolation)
            ),
            candidates: [
                candidate(
                    id: id(38),
                    name: "Press banca plano",
                    primaryMuscle: .chest,
                    exerciseType: .declared(.compound)
                )
            ]
        )

        guard case .variant(let match) = result else {
            return XCTFail("Se esperaba variant por tipo de ejercicio: \(result)")
        }
        XCTAssertTrue(match.differences.contains { $0.feature == .exerciseType })
    }

    // MARK: - N-06

    /// Dos candidatos con la misma clave compiten: no se elige ninguno.
    func testN06TwoCompatibleCandidatesWithTheSameKeyAreAmbiguous() {
        let result: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference(key: "press_banca", name: "Press banca", primaryMuscle: .chest),
            candidates: [
                candidate(
                    id: id(39),
                    name: "Press banca plano",
                    key: "press_banca",
                    primaryMuscle: .chest
                ),
                candidate(
                    id: id(40),
                    name: "Press banca inclinado",
                    key: "press_banca",
                    primaryMuscle: .chest
                )
            ]
        )

        guard case .ambiguous(let match) = result else {
            return XCTFail("Se esperaba ambiguous por clave repetida: \(result)")
        }
        XCTAssertEqual(match.candidateIDs, [id(39), id(40)])
        XCTAssertTrue(match.reasons.contains(.referenceKeyEqual))
        XCTAssertTrue(match.reasons.contains(.multipleCandidates))
    }
}
