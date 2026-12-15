import Foundation

// MARK: - Evidencia

/// Característica que se ha comparado.
enum ReferenceFeature: String, CaseIterable, Hashable {
    case uuid
    case referenceKey
    case name
    case alias
    case primaryMuscle
    case movementFamily
    case movementPattern
    case exerciseType
    case equipment
    case grip
    case gripWidth
    case attachment
    case laterality
    case loadingUnit
}

/// Motivo verificable de una decisión.
enum ResolutionReason: String, Hashable {
    case uuidEqual
    case referenceKeyEqual
    case nameEqual
    case aliasEqual
    case primaryMuscleEqual
    case equipmentEqual
    case gripEqual
    case gripWidthEqual
    case attachmentEqual
    case lateralityEqual
    case loadingUnitEqual
    case movementFamilyEqual
    case inferredFeature
    case unverifiedFeature
    case nameOnlyEvidence
    case multipleCandidates
}

/// Diferencia entre un dato declarado de la referencia y uno del candidato.
struct FeatureComparison: Equatable {
    let feature: ReferenceFeature
    let referenceDescription: String
    let candidateDescription: String
}

// MARK: - Resultados

struct UUIDMatch: Equatable {
    let exerciseID: UUID
    let reasons: [ResolutionReason]
    /// Diferencias declaradas. No se corrige ni se sobrescribe nada.
    let conflicts: [FeatureComparison]
    var hasConflict: Bool { return !conflicts.isEmpty }
}

struct CandidateMatch: Equatable {
    let candidateID: UUID
    let reasons: [ResolutionReason]
    /// Datos que impiden considerar la coincidencia definitiva.
    let missingFeatures: [ReferenceFeature]
}

struct VariantMatch: Equatable {
    let candidateIDs: [UUID]
    let differences: [FeatureComparison]
    let reasons: [ResolutionReason]
}

struct AmbiguousMatch: Equatable {
    let candidateIDs: [UUID]
    let blockingFeatures: [ReferenceFeature]
    let reasons: [ResolutionReason]
}

struct NoMatch: Equatable {
    let evaluatedCandidates: Int
}

struct InsufficientInformation: Equatable {
    let missingFeatures: [ReferenceFeature]
    let reasons: [ResolutionReason]
}

struct SignatureConflict: Equatable {
    let candidateID: UUID
    let conflicts: [FeatureComparison]
    let reasons: [ResolutionReason]
}

/// Resultado del resolutor. Ninguno de los casos autoriza a escribir.
enum ExerciseReferenceResolution: Equatable {
    case uuidMatch(UUIDMatch)
    case candidate(CandidateMatch)
    case variant(VariantMatch)
    case ambiguous(AmbiguousMatch)
    case none(NoMatch)
    case insufficientInformation(InsufficientInformation)
    case conflict(SignatureConflict)
}

// MARK: - Resolutor

/// Compara una definición de referencia con filas persistidas ya preparadas.
///
/// Es puro: no importa SwiftData, no recibe `ModelContext`, no escribe, no
/// crea ejercicios y no usa el orden de la colección para desempatar.
enum ExerciseReferenceResolver {

    /// Ejes cuya contradicción declarada convierte una coincidencia en
    /// conflicto. Es la única definición de la lista: la comparación decide con
    /// ella y la ambigüedad la usa para explicar qué falta.
    private static let blockingFeatures: [ReferenceFeature] = [
        .primaryMuscle,
        .movementFamily,
        .equipment,
        .grip,
        .gripWidth,
        .attachment,
        .laterality,
        .loadingUnit
    ]

    /// Canal por el que ha casado el candidato. Decide el motivo que se añade a
    /// la evidencia, no el resultado.
    private enum MatchChannel: Equatable {
        case referenceKey
        case nameOrAlias
        case movementFamily
    }

    private enum ClassifiedMatches {
        case none
        case one(CandidateExercise)
        case many([CandidateExercise])
    }

    static func resolve(
        reference: ExerciseReference,
        candidates: [CandidateExercise]
    ) -> ExerciseReferenceResolution {
        let ordered: [CandidateExercise] = candidates.sorted {
            $0.id.uuidString < $1.id.uuidString
        }

        // 1. UUID: la única regla que puede afirmar identidad.
        if let uuid: UUID = reference.uuid,
           let match: CandidateExercise = ordered.first(where: { (candidate: CandidateExercise) -> Bool in
               return candidate.id == uuid
           }) {
            let evaluation: Evaluation = evaluate(reference: reference, candidate: match)
            return .uuidMatch(
                UUIDMatch(
                    exerciseID: match.id,
                    reasons: sortedReasons(evaluation.reasons.union([.uuidEqual])),
                    conflicts: sortedComparisons(evaluation.conflicts)
                )
            )
        }

        // 2. Suficiencia: depende solo de la referencia, nunca del número de
        // candidatos ni de que la biblioteca esté vacía.
        guard !isInsufficient(reference) else {
            return .insufficientInformation(
                InsufficientInformation(
                    missingFeatures: sortedFeatures(blockingFeatures),
                    reasons: [.unverifiedFeature]
                )
            )
        }

        // 3. Clave de referencia: reconoce una referencia conocida, no una identidad.
        switch classify(matchesByKey(reference: reference, candidates: ordered)) {
        case .many(let matches):
            return ambiguity(matches, blocking: [.referenceKey], reasons: [.referenceKeyEqual])
        case .one(let candidate):
            return decision(reference: reference, candidate: candidate, channel: .referenceKey)
        case .none:
            break
        }

        // 4. Nombre y alias: solo evidencia, nunca identidad.
        let nameMatches: [CandidateExercise] = matchesByNameOrAlias(
            reference: reference,
            candidates: ordered
        )
        switch classify(nameMatches) {
        case .many(let matches):
            return ambiguity(
                matches,
                blocking: blockingFeaturesForAmbiguity(reference: reference, matches: matches),
                reasons: []
            )
        case .one(let candidate):
            return decision(reference: reference, candidate: candidate, channel: .nameOrAlias)
        case .none:
            break
        }

        // 5. Familia de movimiento: puede señalar una variante, no una identidad.
        switch classify(matchesByFamily(reference: reference, candidates: ordered)) {
        case .many(let matches):
            return ambiguity(matches, blocking: [.movementFamily], reasons: [.movementFamilyEqual])
        case .one(let candidate):
            return decision(reference: reference, candidate: candidate, channel: .movementFamily)
        case .none:
            break
        }

        return .none(NoMatch(evaluatedCandidates: ordered.count))
    }

    // MARK: - Decisión para un candidato único

    /// Decisión única para un candidato que ya ha casado.
    ///
    /// La misma evidencia produce el mismo resultado por clave, por nombre o por
    /// familia: una contradicción declarada es un conflicto venga por donde
    /// venga; una diferencia en un eje no bloqueante es una variante. El canal
    /// solo aporta el motivo y la fuerza de la evidencia.
    private static func decision(
        reference: ExerciseReference,
        candidate: CandidateExercise,
        channel: MatchChannel
    ) -> ExerciseReferenceResolution {
        let evaluation: Evaluation = evaluate(reference: reference, candidate: candidate)
        let reasons: [ResolutionReason] = sortedReasons(
            evaluation.reasons.union([evidence(for: channel, reference: reference, candidate: candidate)])
        )

        if !evaluation.conflicts.isEmpty {
            return .conflict(
                SignatureConflict(
                    candidateID: candidate.id,
                    conflicts: sortedComparisons(evaluation.conflicts),
                    reasons: reasons
                )
            )
        }
        if !evaluation.differences.isEmpty {
            return .variant(
                VariantMatch(
                    candidateIDs: [candidate.id],
                    differences: sortedComparisons(evaluation.differences),
                    reasons: reasons
                )
            )
        }

        // La familia sola no identifica un ejercicio: mismo movimiento, sin
        // datos suficientes para afirmar que sea el mismo.
        if channel == .movementFamily {
            return .insufficientInformation(
                InsufficientInformation(
                    missingFeatures: sortedFeatures(Array(evaluation.missing)),
                    reasons: sortedReasons(Set(reasons).union([.unverifiedFeature]))
                )
            )
        }

        var finalReasons: Set<ResolutionReason> = Set(reasons)
        // El nombre (o su alias) es la única evidencia: no hay ninguna otra
        // característica que la respalde y el llamador debe saberlo.
        if channel == .nameOrAlias, evaluation.reasons.isEmpty {
            finalReasons.insert(.nameOnlyEvidence)
        }

        return .candidate(
            CandidateMatch(
                candidateID: candidate.id,
                reasons: sortedReasons(finalReasons),
                missingFeatures: sortedFeatures(Array(evaluation.missing))
            )
        )
    }

    private static func evidence(
        for channel: MatchChannel,
        reference: ExerciseReference,
        candidate: CandidateExercise
    ) -> ResolutionReason {
        switch channel {
        case .referenceKey:
            return .referenceKeyEqual
        case .nameOrAlias:
            return normalized(reference.name) == normalized(candidate.name) ? .nameEqual : .aliasEqual
        case .movementFamily:
            return .movementFamilyEqual
        }
    }

    // MARK: - Evaluación de firma

    private struct Evaluation {
        var reasons: Set<ResolutionReason> = []
        var conflicts: [FeatureComparison] = []
        var differences: [FeatureComparison] = []
        var missing: Set<ReferenceFeature> = []
    }

    private static func evaluate(
        reference: ExerciseReference,
        candidate: CandidateExercise
    ) -> Evaluation {
        var evaluation: Evaluation = Evaluation()

        compare(
            feature: .equipment,
            reference: reference.signature.equipment,
            candidate: candidate.signature.equipment,
            equalReason: .equipmentEqual,
            describe: { (value: EquipmentType) -> String in value.rawValue },
            into: &evaluation
        )
        compare(
            feature: .grip,
            reference: reference.signature.grip,
            candidate: candidate.signature.grip,
            equalReason: .gripEqual,
            describe: { (value: ReferenceGrip) -> String in value.rawValue },
            into: &evaluation
        )
        compare(
            feature: .gripWidth,
            reference: reference.signature.gripWidth,
            candidate: candidate.signature.gripWidth,
            equalReason: .gripWidthEqual,
            describe: { (value: ReferenceGripWidth) -> String in value.rawValue },
            into: &evaluation
        )
        compare(
            feature: .attachment,
            reference: reference.signature.attachment,
            candidate: candidate.signature.attachment,
            equalReason: .attachmentEqual,
            describe: { (value: ReferenceAttachment) -> String in value.rawValue },
            into: &evaluation
        )
        compare(
            feature: .laterality,
            reference: reference.signature.laterality,
            candidate: candidate.signature.laterality,
            equalReason: .lateralityEqual,
            describe: { (value: ReferenceLaterality) -> String in value.rawValue },
            into: &evaluation
        )
        compare(
            feature: .loadingUnit,
            reference: reference.signature.loadingUnit,
            candidate: candidate.signature.loadingUnit,
            equalReason: .loadingUnitEqual,
            describe: { (value: ReferenceLoadingUnit) -> String in value.rawValue },
            into: &evaluation
        )
        compare(
            feature: .movementPattern,
            reference: reference.signature.movementPattern,
            candidate: candidate.signature.movementPattern,
            equalReason: nil,
            describe: { (value: ReferenceMovementPattern) -> String in value.rawValue },
            into: &evaluation
        )
        compare(
            feature: .exerciseType,
            reference: reference.signature.exerciseType,
            candidate: candidate.signature.exerciseType,
            equalReason: nil,
            describe: { (value: ReferenceExerciseType) -> String in value.rawValue },
            into: &evaluation
        )

        // Familia de movimiento.
        let familyReference: ReferenceValue<String> = reference.signature.movementFamily
        let familyCandidate: ReferenceValue<String> = candidate.signature.movementFamily
        if let referenceFamily: String = familyReference.value,
           let candidateFamily: String = familyCandidate.value {
            if normalized(referenceFamily) == normalized(candidateFamily) {
                evaluation.reasons.insert(.movementFamilyEqual)
            } else if familyReference.isDeclared && familyCandidate.isDeclared {
                evaluation.conflicts.append(
                    FeatureComparison(
                        feature: .movementFamily,
                        referenceDescription: referenceFamily,
                        candidateDescription: candidateFamily
                    )
                )
            }
        } else {
            evaluation.missing.insert(.movementFamily)
        }

        // Músculo principal.
        if let referenceMuscle: MuscleGroup = reference.primaryMuscle,
           let candidateMuscle: MuscleGroup = candidate.primaryMuscle {
            if referenceMuscle == candidateMuscle {
                evaluation.reasons.insert(.primaryMuscleEqual)
            } else {
                evaluation.conflicts.append(
                    FeatureComparison(
                        feature: .primaryMuscle,
                        referenceDescription: referenceMuscle.rawValue,
                        candidateDescription: candidateMuscle.rawValue
                    )
                )
            }
        } else {
            evaluation.missing.insert(.primaryMuscle)
        }

        return evaluation
    }

    /// Compara un eje. La lista `blockingFeatures` decide si una diferencia es
    /// una contradicción declarada (conflicto) o una variante, y si la falta del
    /// dato debe señalarse.
    private static func compare<Value: Equatable>(
        feature: ReferenceFeature,
        reference: ReferenceValue<Value>,
        candidate: ReferenceValue<Value>,
        equalReason: ResolutionReason?,
        describe: (Value) -> String,
        into evaluation: inout Evaluation
    ) {
        let blocking: Bool = blockingFeatures.contains(feature)

        guard let referenceValue: Value = reference.value,
              let candidateValue: Value = candidate.value else {
            if blocking {
                evaluation.missing.insert(feature)
            }
            return
        }

        if reference.isDeclared && candidate.isDeclared {
            if referenceValue == candidateValue {
                if let equalReason {
                    evaluation.reasons.insert(equalReason)
                }
            } else if blocking {
                evaluation.conflicts.append(
                    FeatureComparison(
                        feature: feature,
                        referenceDescription: describe(referenceValue),
                        candidateDescription: describe(candidateValue)
                    )
                )
            } else {
                evaluation.differences.append(
                    FeatureComparison(
                        feature: feature,
                        referenceDescription: describe(referenceValue),
                        candidateDescription: describe(candidateValue)
                    )
                )
            }
            return
        }

        // Al menos un lado es inferido: la igualdad no es definitiva y la
        // diferencia no se usa como contradicción declarada.
        evaluation.reasons.insert(.inferredFeature)
        if blocking {
            evaluation.missing.insert(feature)
        }
    }

    // MARK: - Búsquedas

    private static func matchesByKey(
        reference: ExerciseReference,
        candidates: [CandidateExercise]
    ) -> [CandidateExercise] {
        guard let key: String = trimmed(reference.referenceKey) else { return [] }
        return candidates.filter { (candidate: CandidateExercise) -> Bool in
            return trimmed(candidate.referenceKey) == key
        }
    }

    private static func matchesByNameOrAlias(
        reference: ExerciseReference,
        candidates: [CandidateExercise]
    ) -> [CandidateExercise] {
        let referenceNames: Set<String> = normalizedNames(
            name: reference.name,
            aliases: reference.aliases
        )
        guard !referenceNames.isEmpty else { return [] }
        return candidates.filter { (candidate: CandidateExercise) -> Bool in
            let candidateNames: Set<String> = normalizedNames(
                name: candidate.name,
                aliases: candidate.aliases
            )
            return !referenceNames.isDisjoint(with: candidateNames)
        }
    }

    private static func matchesByFamily(
        reference: ExerciseReference,
        candidates: [CandidateExercise]
    ) -> [CandidateExercise] {
        guard let referenceFamily: String = reference.signature.movementFamily.value else { return [] }
        let normalizedReference: String = normalized(referenceFamily)
        return candidates.filter { (candidate: CandidateExercise) -> Bool in
            guard let candidateFamily: String = candidate.signature.movementFamily.value else { return false }
            return normalized(candidateFamily) == normalizedReference
        }
    }

    private static func blockingFeaturesForAmbiguity(
        reference: ExerciseReference,
        matches: [CandidateExercise]
    ) -> [ReferenceFeature] {
        var features: Set<ReferenceFeature> = [.name]
        for candidate in matches {
            let evaluation: Evaluation = evaluate(reference: reference, candidate: candidate)
            features.formUnion(evaluation.missing)
        }
        let blocking: Set<ReferenceFeature> = Set(blockingFeatures)
        let relevant: [ReferenceFeature] = features.intersection(blocking).sorted { $0.rawValue < $1.rawValue }
        return relevant.isEmpty ? [.name] : relevant
    }

    // MARK: - Utilidades

    /// Construye el resultado de ambigüedad: es el único sitio donde se arma
    /// `AmbiguousMatch`, así que todos los canales lo explican igual.
    private static func ambiguity(
        _ matches: [CandidateExercise],
        blocking: [ReferenceFeature],
        reasons: [ResolutionReason]
    ) -> ExerciseReferenceResolution {
        return .ambiguous(
            AmbiguousMatch(
                candidateIDs: identifiers(of: matches),
                blockingFeatures: blocking,
                reasons: sortedReasons(Set(reasons).union([.multipleCandidates]))
            )
        )
    }

    private static func classify(_ matches: [CandidateExercise]) -> ClassifiedMatches {
        guard let first: CandidateExercise = matches.first else { return .none }
        return matches.count == 1 ? .one(first) : .many(matches)
    }

    private static func identifiers(of matches: [CandidateExercise]) -> [UUID] {
        return matches.map(\.id).sorted { (first: UUID, second: UUID) -> Bool in
            return first.uuidString < second.uuidString
        }
    }

    private static func isInsufficient(_ reference: ExerciseReference) -> Bool {
        if reference.uuid != nil || trimmed(reference.referenceKey) != nil {
            return false
        }
        if reference.primaryMuscle != nil {
            return false
        }
        if normalizedNames(name: reference.name, aliases: reference.aliases).isEmpty {
            return true
        }
        return !hasAnyKnownSignatureValue(reference.signature)
    }

    private static func hasAnyKnownSignatureValue(_ signature: VariantSignature) -> Bool {
        let values: [Bool] = [
            signature.movementFamily.isKnown,
            signature.movementPattern.isKnown,
            signature.exerciseType.isKnown,
            signature.equipment.isKnown,
            signature.grip.isKnown,
            signature.gripWidth.isKnown,
            signature.attachment.isKnown,
            signature.laterality.isKnown,
            signature.loadingUnit.isKnown
        ]
        return values.contains(true)
    }

    private static func normalizedNames(name: String, aliases: [String]) -> Set<String> {
        var names: [String] = [name]
        names.append(contentsOf: aliases)
        let normalizedValues: [String] = names
            .map { (value: String) -> String in normalized(value) }
            .filter { (value: String) -> Bool in !value.isEmpty }
        return Set(normalizedValues)
    }

    private static func normalized(_ text: String) -> String {
        return ExerciseRules.normalizedName(text)
    }

    private static func trimmed(_ text: String?) -> String? {
        guard let text else { return nil }
        let value: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func sortedReasons(_ reasons: Set<ResolutionReason>) -> [ResolutionReason] {
        return reasons.sorted { (first: ResolutionReason, second: ResolutionReason) -> Bool in
            return first.rawValue < second.rawValue
        }
    }

    private static func sortedFeatures(_ features: [ReferenceFeature]) -> [ReferenceFeature] {
        return Set(features).sorted { (first: ReferenceFeature, second: ReferenceFeature) -> Bool in
            return first.rawValue < second.rawValue
        }
    }

    private static func sortedComparisons(_ comparisons: [FeatureComparison]) -> [FeatureComparison] {
        return comparisons.sorted { (first: FeatureComparison, second: FeatureComparison) -> Bool in
            if first.feature.rawValue != second.feature.rawValue {
                return first.feature.rawValue < second.feature.rawValue
            }
            if first.referenceDescription != second.referenceDescription {
                return first.referenceDescription < second.referenceDescription
            }
            return first.candidateDescription < second.candidateDescription
        }
    }
}
