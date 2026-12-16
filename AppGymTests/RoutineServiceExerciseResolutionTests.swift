import XCTest
import Foundation
import SwiftData

@testable import AppGym

/// Pruebas de la tabla de decisión de F3.1 en `RoutineService`.
///
/// Usan el mismo contenedor SwiftData en memoria que el resto de la suite y el
/// catálogo real empaquetado. No hay un sistema de persistencia paralelo.
///
/// Validación estática: este archivo se ha revisado, pero en el entorno de
/// trabajo (Windows sin Xcode) no se ha compilado ni ejecutado.
@MainActor
final class RoutineServiceExerciseResolutionTests: XCTestCase {

    // MARK: - Andamiaje

    private func makeContext() throws -> ModelContext {
        let schema: Schema = Schema(versionedSchema: AppSchemaV9.self)
        let configuration: ModelConfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container: ModelContainer = try ModelContainer(for: schema, configurations: [configuration])
        let context: ModelContext = ModelContext(container)
        context.autosaveEnabled = false
        return context
    }

    private func makePreferences() -> OnboardingPreferences {
        var preferences: OnboardingPreferences = OnboardingPreferences.defaults
        preferences.availablePlates = [1.25, 2.5, 5.0, 10.0, 20.0]
        return preferences
    }

    /// Semana sintética con los 47 ejercicios únicos del catálogo real, en una
    /// sola sesión. Se construye con los mismos valores que usa
    /// `RoutineGenerator`, sin parser de splits.
    private func makeWeek(catalog: ExerciseCatalogStore) -> GeneratedWeek {
        var records: [CatalogExerciseRecord] = []
        var seen: Set<String> = []

        for variant in catalog.file.levels.single + catalog.file.levels.double + catalog.file.levels.triple {
            for record in variant.exercises {
                guard seen.insert(ExerciseRules.normalizedName(record.name)).inserted else { continue }
                records.append(record)
            }
        }

        let exercises: [GeneratedExercise] = records.map { record in
            return GeneratedExercise(
                id: ExerciseRules.normalizedName(record.name),
                name: record.name,
                sets: record.sets,
                repsMin: record.repsMin,
                repsMax: record.repsMax,
                restSeconds: record.restSeconds,
                isCompound: record.isCompound,
                primaryMuscles: ExerciseRules.primaryMuscles(for: record),
                secondaryMuscles: ExerciseRules.secondaryMuscles(for: record),
                equipment: ExerciseRules.equipment(for: record.name),
                requiresStraps: record.requiresStraps,
                notes: record.notes,
                primaryMuscleText: record.primaryRaw,
                secondaryMuscleText: record.secondaryRaw,
                unmappedMuscles: []
            )
        }

        XCTAssertEqual(exercises.count, 45, "El catálogo debe aportar 45 ejercicios únicos")

        let session: GeneratedSession = GeneratedSession(
            id: "0-test",
            index: 0,
            routine: .legs,
            variantSuffix: "",
            name: "SESIÓN DE PRUEBA",
            exercises: exercises
        )

        return GeneratedWeek(
            w: 1,
            l: 1,
            u: 0,
            splitExpression: "TEST",
            sessions: [session],
            notices: [],
            limitations: []
        )
    }

    @discardableResult
    private func applyWeek(_ week: GeneratedWeek, in context: ModelContext) throws -> RoutineApplicationResult {
        var plan: RoutinePlanDraft = RoutinePlanDraft()
        plan.mode = .automatic
        return try RoutineService.apply(
            plan: plan,
            preferences: makePreferences(),
            context: context,
            generatedWeek: week
        )
    }

    private func exerciseCount(in context: ModelContext) throws -> Int {
        return try context.fetchCount(FetchDescriptor<Exercise>())
    }

    private func routineCount(in context: ModelContext) throws -> Int {
        return try context.fetchCount(FetchDescriptor<Routine>())
    }

    private func logCount(in context: ModelContext) throws -> Int {
        return try context.fetchCount(FetchDescriptor<WorkoutSetLog>())
    }

    /// Nombres de los ejercicios sembrados que la matriz de F3.1 da como
    /// demostrados (clave canónica idéntica a la del catálogo).
    private let demonstratedNames: [String] = [
        "Aduccion de cadera en maquina",
        "Flexion de pierna sentado",
        "Flexion de pierna estirado",
        "Elevaciones laterales mancuerna",
        "Elevaciones laterales en máquina",
        "Elevaciones laterales en polea",
        "Extension de quadriceps",
        "Cruces de polea sentado"
    ]

    // MARK: - D-01

    func testD01EmptyLibraryCreatesTheWholeCatalog() throws {
        let context: ModelContext = try makeContext()
        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())

        let result: RoutineApplicationResult = try applyWeek(week, in: context)

        XCTAssertEqual(result.createdRoutineCount, 1)
        XCTAssertEqual(try exerciseCount(in: context), 47)

        let links: [RoutineExercise] = try context.fetch(FetchDescriptor<RoutineExercise>())
        XCTAssertEqual(links.count, 47)

        let generated: [String: GeneratedExercise] = Dictionary(
            uniqueKeysWithValues: week.sessions[0].exercises.map { ($0.name, $0) }
        )
        for link in links {
            let name: String = try XCTUnwrap(link.exercise?.name)
            let definition: GeneratedExercise = try XCTUnwrap(generated[name])
            XCTAssertEqual(link.defaultSets, definition.sets)
            XCTAssertEqual(link.targetRepsMin, definition.repsMin)
            XCTAssertEqual(link.targetRepsMax, definition.repsMax)
            XCTAssertEqual(link.restSeconds, definition.restSeconds)
            XCTAssertEqual(link.notes, definition.notes)
            XCTAssertEqual(link.exercise?.trackingMode, .reps)
            XCTAssertEqual(link.exercise?.primaryMuscles, definition.primaryMuscles)
        }
    }

    // MARK: - D-02

    func testD02SeededLibraryReusesTheEightDemonstratedExercises() throws {
        let context: ModelContext = try makeContext()
        MockDataGenerator.seedIfNeeded(context: context)
        XCTAssertEqual(try exerciseCount(in: context), 66)

        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())
        let result: RoutineApplicationResult = try applyWeek(week, in: context)

        XCTAssertEqual(result.createdRoutineCount, 1)
        XCTAssertEqual(try exerciseCount(in: context), 105)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineExercise>()), 47)
    }

    // MARK: - D-03

    func testD03ReusedExercisesKeepTheirUUIDAndAreLinked() throws {
        let context: ModelContext = try makeContext()
        MockDataGenerator.seedIfNeeded(context: context)

        let before: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
        let originalIDs: Set<UUID> = Set(before
            .filter { demonstratedNames.contains($0.name) }
            .map(\.id))
        XCTAssertEqual(originalIDs.count, 8)

        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())
        try applyWeek(week, in: context)

        let after: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
        let afterIDs: Set<UUID> = Set(after.map(\.id))
        XCTAssertTrue(originalIDs.isSubset(of: afterIDs))

        let links: [RoutineExercise] = try context.fetch(FetchDescriptor<RoutineExercise>())
        let linkedIDs: Set<UUID> = Set(links.compactMap { $0.exercise?.id })
        XCTAssertTrue(originalIDs.isSubset(of: linkedIDs))

        // Ninguna de las 8 correspondencias ha creado una segunda fila con el
        // nombre del catálogo.
        XCTAssertEqual(after.filter { $0.name == "Curl femoral sentado" }.count, 0)
        XCTAssertEqual(after.filter { $0.name == "Aductores en máquina" }.count, 0)
        XCTAssertEqual(after.filter { $0.name == "Seated cable fly" }.count, 0)
        XCTAssertEqual(after.filter { $0.name == "Extensión de cuádriceps en máquina" }.count, 0)
    }

    // MARK: - D-04

    func testD04AmbiguousMatchStopsTheGenerationWithoutChanges() throws {
        let context: ModelContext = try makeContext()
        let first: Exercise = Exercise(name: "Elevaciones laterales en máquina", muscleGroup: .deltoidLateral)
        let second: Exercise = Exercise(name: "Elevaciones laterales en máquina", muscleGroup: .deltoidLateral)
        context.insert(first)
        context.insert(second)
        try context.save()

        let exercisesBefore: Int = try exerciseCount(in: context)
        let routinesBefore: Int = try routineCount(in: context)
        let logsBefore: Int = try logCount(in: context)

        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())

        XCTAssertThrowsError(try applyWeek(week, in: context)) { error in
            guard case RoutineService.ExerciseResolutionError.ambiguousExerciseMatch(let exercise, let candidates) = error else {
                return XCTFail("Se esperaba ambiguousExerciseMatch: \(error)")
            }
            XCTAssertEqual(candidates, 2)
            XCTAssertEqual(ExerciseRules.normalizedName(exercise), "elevaciones laterales en maquina")
        }

        XCTAssertEqual(try exerciseCount(in: context), exercisesBefore)
        XCTAssertEqual(try routineCount(in: context), routinesBefore)
        XCTAssertEqual(try logCount(in: context), logsBefore)
    }

    // MARK: - D-05

    /// Con el catálogo actual el conflicto no se puede provocar desde `apply`:
    /// el equipamiento de la referencia es inferido y el músculo del candidato
    /// no se compara. Se prueba la tabla de decisión y el mensaje, y el
    /// resolutor cubre la detección en R-05, R-06, R-07, R-08 y R-16.
    func testD05ConflictStopsWithAReadableDetail() {
        let reference: ExerciseReference = ExerciseReference(
            name: "Elevaciones laterales en máquina",
            primaryMuscle: .deltoidLateral
        )
        let conflict: SignatureConflict = SignatureConflict(
            candidateID: UUID(),
            conflicts: [
                FeatureComparison(
                    feature: .equipment,
                    referenceDescription: "Mancuernas",
                    candidateDescription: "Multipower"
                )
            ],
            reasons: [.nameEqual]
        )

        let action: RoutineService.ExerciseLinkAction = RoutineService.action(
            for: .conflict(conflict),
            reference: reference,
            candidates: []
        )
        guard case .stopConflict(let detail) = action else {
            return XCTFail("Se esperaba stopConflict: \(action)")
        }
        XCTAssertTrue(detail.contains("equipamiento"))
        XCTAssertTrue(detail.contains("Mancuernas"))
        XCTAssertTrue(detail.contains("Multipower"))

        let message: String = RoutineService.ExerciseResolutionError
            .conflictingExerciseMatch(exercise: reference.name, detail: detail)
            .errorDescription ?? ""
        XCTAssertTrue(message.contains(reference.name))
        XCTAssertTrue(message.contains(detail))
    }

    func testD05bDecisionTableMapsEveryOutcome() {
        let identifier: UUID = UUID()
        let reference: ExerciseReference = ExerciseReference(name: "Remo")
        let namedReference: ExerciseReference = ExerciseReference(uuid: identifier, name: "Remo")
        let keyedReference: ExerciseReference = ExerciseReference(referenceKey: "remo", name: "Remo")
        let keyedCandidate: CandidateExercise = CandidateExercise(
            id: identifier,
            name: "Remo",
            referenceKey: "remo"
        )

        XCTAssertEqual(
            RoutineService.action(for: .uuidMatch(UUIDMatch(exerciseID: identifier, reasons: [.uuidEqual], conflicts: [])), reference: reference, candidates: []),
            .reuse(identifier)
        )
        // Solo la clave semántica autoriza la reutilización de un candidato.
        XCTAssertEqual(
            RoutineService.action(for: .candidate(CandidateMatch(candidateID: identifier, reasons: [.referenceKeyEqual], missingFeatures: [])), reference: reference, candidates: []),
            .reuse(identifier)
        )
        XCTAssertEqual(
            RoutineService.action(for: .candidate(CandidateMatch(candidateID: identifier, reasons: [.nameEqual], missingFeatures: [])), reference: reference, candidates: []),
            .create
        )
        // Una referencia que declara un UUID desconocido no se reutiliza por
        // coincidencia semántica, ni aunque la clave coincida.
        XCTAssertEqual(
            RoutineService.action(for: .candidate(CandidateMatch(candidateID: identifier, reasons: [.referenceKeyEqual, .nameEqual], missingFeatures: [])), reference: namedReference, candidates: []),
            .create
        )
        XCTAssertEqual(
            RoutineService.action(for: .none(NoMatch(evaluatedCandidates: 3)), reference: reference, candidates: []),
            .create
        )
        // F31-01: una variante con un único candidato de la misma clave
        // reutiliza. Nunca crea una segunda fila con la misma clave.
        XCTAssertEqual(
            RoutineService.action(
                for: .variant(variantMatch([identifier])),
                reference: keyedReference,
                candidates: [keyedCandidate]
            ),
            .reuse(identifier)
        )
        // Sin candidato confirmado no se reutiliza ni se crea: se detiene.
        guard case .stopUnresolvedVariant = RoutineService.action(
            for: .variant(variantMatch([identifier])),
            reference: keyedReference,
            candidates: []
        ) else {
            return XCTFail("Una variante sin candidato confirmado debe detenerse")
        }
        guard case .stopUnresolvedVariant = RoutineService.action(
            for: .variant(variantMatch([identifier])),
            reference: ExerciseReference(uuid: identifier, referenceKey: "remo", name: "Remo"),
            candidates: [keyedCandidate]
        ) else {
            return XCTFail("Una variante con UUID declarado no puede reutilizarse")
        }
        guard case .stopUnresolvedVariant = RoutineService.action(
            for: .variant(variantMatch([identifier])),
            reference: keyedReference,
            candidates: [CandidateExercise(id: identifier, name: "Remo", referenceKey: "otra_clave")]
        ) else {
            return XCTFail("Una variante con otra clave semántica no puede reutilizarse")
        }
        // Varias identidades en la variante: nunca se elige una al azar.
        guard case .stopUnresolvedVariant = RoutineService.action(
            for: .variant(variantMatch([identifier, UUID()])),
            reference: keyedReference,
            candidates: [keyedCandidate]
        ) else {
            return XCTFail("Una variante con varias identidades debe detenerse")
        }
        XCTAssertEqual(
            RoutineService.action(
                for: .insufficientInformation(InsufficientInformation(missingFeatures: [.equipment], reasons: [.unverifiedFeature])),
                reference: reference,
                candidates: []
            ),
            .create
        )
        XCTAssertEqual(
            RoutineService.action(
                for: .ambiguous(AmbiguousMatch(candidateIDs: [identifier], blockingFeatures: [.name], reasons: [.multipleCandidates])),
                reference: reference,
                candidates: []
            ),
            .stopAmbiguous(candidates: 1)
        )
        guard case .stopConflict = RoutineService.action(
            for: .conflict(SignatureConflict(candidateID: identifier, conflicts: [], reasons: [.nameEqual])),
            reference: reference,
            candidates: []
        ) else {
            return XCTFail("Se esperaba stopConflict")
        }
    }

    /// Variante con diferencias explícitas. Por defecto lleva la única que hoy
    /// se admite como reutilizable: COMPLEJO/AISLAMIENTO.
    private func variantMatch(
        _ candidateIDs: [UUID],
        differences: [ReferenceFeature] = [.exerciseType]
    ) -> VariantMatch {
        return VariantMatch(
            candidateIDs: candidateIDs,
            differences: differences.map { (feature: ReferenceFeature) -> FeatureComparison in
                return FeatureComparison(
                    feature: feature,
                    referenceDescription: "definición del catálogo",
                    candidateDescription: "ejercicio guardado"
                )
            },
            reasons: [.referenceKeyEqual]
        )
    }

    // MARK: - D-19: solo la diferencia COMPLEJO/AISLAMIENTO admite variante

    /// F3.1.3: una variante solo reutiliza cuando la diferencia declarada es
    /// **exclusivamente** COMPLEJO/AISLAMIENTO. Cualquier otro eje, una lista
    /// vacía, varios candidatos, otra clave o un UUID declarado detienen la
    /// generación con un motivo concreto.
    func testD19OnlyTheExerciseTypeDifferenceAllowsReuse() {
        let identifier: UUID = UUID()
        let reference: ExerciseReference = ExerciseReference(referenceKey: "remo", name: "Remo")
        let candidate: CandidateExercise = CandidateExercise(
            id: identifier,
            name: "Remo",
            referenceKey: "remo"
        )

        // Solo exerciseType: reutiliza el UUID existente.
        XCTAssertEqual(
            RoutineService.action(
                for: .variant(variantMatch([identifier], differences: [.exerciseType])),
                reference: reference,
                candidates: [candidate]
            ),
            .reuse(identifier)
        )

        // Cada fila de la tabla que debe detenerse, con el motivo que debe
        // aparecer en el mensaje para que el diagnóstico sea posible.
        let stopped: [
            (
                name: String,
                resolution: ExerciseReferenceResolution,
                reference: ExerciseReference,
                candidates: [CandidateExercise],
                expectedDetail: String
            )
        ] = [
            (
                "solo movementPattern",
                .variant(variantMatch([identifier], differences: [.movementPattern])),
                reference,
                [candidate],
                "patrón de movimiento"
            ),
            (
                "exerciseType y movementPattern",
                .variant(variantMatch([identifier], differences: [.exerciseType, .movementPattern])),
                reference,
                [candidate],
                "patrón de movimiento"
            ),
            (
                "otra característica",
                .variant(variantMatch([identifier], differences: [.equipment])),
                reference,
                [candidate],
                "equipamiento"
            ),
            (
                "lista de diferencias vacía",
                .variant(variantMatch([identifier], differences: [])),
                reference,
                [candidate],
                "ninguna diferencia"
            ),
            (
                "más de un candidato",
                .variant(variantMatch([identifier, UUID()])),
                reference,
                [candidate],
                "2 ejercicios"
            ),
            (
                "clave del candidato distinta",
                .variant(variantMatch([identifier])),
                reference,
                [CandidateExercise(id: identifier, name: "Remo", referenceKey: "otra_clave")],
                "misma clave"
            ),
            (
                "UUID declarado",
                .variant(variantMatch([identifier])),
                ExerciseReference(uuid: identifier, referenceKey: "remo", name: "Remo"),
                [candidate],
                "identificador"
            )
        ]

        for item in stopped {
            let action: RoutineService.ExerciseLinkAction = RoutineService.action(
                for: item.resolution,
                reference: item.reference,
                candidates: item.candidates
            )
            guard case .stopUnresolvedVariant(let detail) = action else {
                return XCTFail("«\(item.name)» debía detenerse: \(action)")
            }
            XCTAssertTrue(
                detail.contains(item.expectedDetail),
                "«\(item.name)» debe explicar el motivo; detalle recibido: \(detail)"
            )
        }
    }

    // MARK: - D-20: una clave semántica vacía nunca autoriza la reutilización

    /// F3.1.3.1: la clave semántica es la única evidencia que confirma a qué
    /// ejercicio pertenece una variante. Si está vacía o solo tiene espacios, la
    /// variante se detiene: no se reutiliza nada y no se crea nada.
    ///
    /// El caso está montado para que la clave sea la única causa posible de la
    /// parada: una sola diferencia `.exerciseType`, un solo candidato con su
    /// clave válida y una referencia sin UUID.
    func testD20EmptySemanticKeyNeverAllowsVariantReuse() {
        let identifier: UUID = UUID()
        let candidate: CandidateExercise = CandidateExercise(
            id: identifier,
            name: "Remo",
            referenceKey: "remo"
        )

        // Vacía, solo espacios y solo espacios en blanco de otro tipo. La última
        // no declara clave ninguna.
        let references: [ExerciseReference] = [
            ExerciseReference(referenceKey: "", name: "Remo"),
            ExerciseReference(referenceKey: "   ", name: "Remo"),
            ExerciseReference(referenceKey: "\n\t ", name: "Remo"),
            ExerciseReference(name: "Remo")
        ]

        for reference in references {
            let action: RoutineService.ExerciseLinkAction = RoutineService.action(
                for: .variant(variantMatch([identifier], differences: [.exerciseType])),
                reference: reference,
                candidates: [candidate]
            )
            guard case .stopUnresolvedVariant(let detail) = action else {
                return XCTFail(
                    "Una variante sin clave semántica no puede reutilizarse: \(action)"
                )
            }
            XCTAssertTrue(
                detail.contains("clave semántica"),
                "El mensaje debe señalar la clave semántica; detalle recibido: \(detail)"
            )
        }

        // Control positivo: la misma variante con la clave declarada reutiliza.
        // Demuestra que la parada anterior era por la clave y no por el número de
        // candidatos ni por la lista de diferencias.
        XCTAssertEqual(
            RoutineService.action(
                for: .variant(variantMatch([identifier], differences: [.exerciseType])),
                reference: ExerciseReference(referenceKey: "remo", name: "Remo"),
                candidates: [candidate]
            ),
            .reuse(identifier)
        )
    }

    // MARK: - D-12 … D-17: la clave semántica es la única evidencia que reutiliza

    private let nameOnlyCandidateID: UUID = UUID(uuidString: "A1D10000-0000-4000-8000-000000000012")!

    func testD12NameOnlyCandidateIsNotReused() {
        let reference: ExerciseReference = ExerciseReference(name: "Sentadilla trasera")
        let resolution: ExerciseReferenceResolution = .candidate(
            CandidateMatch(
                candidateID: nameOnlyCandidateID,
                reasons: [.nameEqual],
                missingFeatures: [.equipment]
            )
        )

        XCTAssertEqual(RoutineService.action(for: resolution, reference: reference, candidates: []), .create)
    }

    func testD13AliasOnlyCandidateIsNotReused() {
        let reference: ExerciseReference = ExerciseReference(name: "Sentadilla")
        let resolution: ExerciseReferenceResolution = .candidate(
            CandidateMatch(
                candidateID: nameOnlyCandidateID,
                reasons: [.aliasEqual],
                missingFeatures: []
            )
        )

        XCTAssertEqual(RoutineService.action(for: resolution, reference: reference, candidates: []), .create)
    }

    func testD14KeyMatchIsReused() {
        let reference: ExerciseReference = ExerciseReference(
            referenceKey: "press banca plano",
            name: "Press de banca"
        )
        // Los datos ausentes no impiden reutilizar: la clave es la evidencia.
        let withMissing: ExerciseReferenceResolution = .candidate(
            CandidateMatch(
                candidateID: nameOnlyCandidateID,
                reasons: [.referenceKeyEqual],
                missingFeatures: [.equipment, .primaryMuscle]
            )
        )
        let withoutMissing: ExerciseReferenceResolution = .candidate(
            CandidateMatch(
                candidateID: nameOnlyCandidateID,
                reasons: [.nameEqual, .referenceKeyEqual],
                missingFeatures: []
            )
        )

        XCTAssertEqual(RoutineService.action(for: withMissing, reference: reference, candidates: []), .reuse(nameOnlyCandidateID))
        XCTAssertEqual(RoutineService.action(for: withoutMissing, reference: reference, candidates: []), .reuse(nameOnlyCandidateID))
    }

    func testD15NameAndFeaturesWithoutKeyAreNotReused() {
        let reference: ExerciseReference = ExerciseReference(name: "Press de banca")
        let resolution: ExerciseReferenceResolution = .candidate(
            CandidateMatch(
                candidateID: nameOnlyCandidateID,
                reasons: [.nameEqual, .equipmentEqual, .primaryMuscleEqual],
                missingFeatures: []
            )
        )

        XCTAssertEqual(RoutineService.action(for: resolution, reference: reference, candidates: []), .create)
    }

    func testD16DeclaredUUIDWithoutMatchIsNotReplaced() {
        let declaredID: UUID = UUID(uuidString: "A1D10000-0000-4000-8000-000000000016")!
        let reference: ExerciseReference = ExerciseReference(
            uuid: declaredID,
            referenceKey: "press banca plano",
            name: "Press de banca"
        )
        let resolution: ExerciseReferenceResolution = .candidate(
            CandidateMatch(
                candidateID: nameOnlyCandidateID,
                reasons: [.referenceKeyEqual, .nameEqual],
                missingFeatures: []
            )
        )

        XCTAssertNotEqual(declaredID, nameOnlyCandidateID)
        XCTAssertEqual(RoutineService.action(for: resolution, reference: reference, candidates: []), .create)
    }

    func testD17KeyMatchWithDeclaredContradictionStopsTheGeneration() {
        let reference: ExerciseReference = ExerciseReference(
            referenceKey: "press banca plano",
            name: "Press de banca",
            signature: VariantSignature(
                exerciseType: .declared(.compound),
                equipment: .declared(.olympicBar)
            )
        )
        let candidate: CandidateExercise = CandidateExercise(
            id: nameOnlyCandidateID,
            name: "Press de banca",
            referenceKey: "press banca plano",
            signature: VariantSignature(
                exerciseType: .declared(.compound),
                equipment: .declared(.dumbbell)
            )
        )

        let resolution: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference,
            candidates: [candidate]
        )

        guard case .conflict = resolution else {
            return XCTFail("La contradicción declarada debía ser conflicto: \(resolution)")
        }
        guard case .stopConflict(let detail) = RoutineService.action(for: resolution, reference: reference, candidates: []) else {
            return XCTFail("Se esperaba stopConflict")
        }
        XCTAssertTrue(detail.contains("equipamiento"))
        XCTAssertTrue(detail.contains("Barra olímpica"))
        XCTAssertTrue(detail.contains("Mancuernas"))
    }

    // MARK: - D-06

    func testD06CustomNamedExerciseIsNeverReused() throws {
        let context: ModelContext = try makeContext()
        let custom: Exercise = Exercise(name: "Mi ejercicio", muscleGroup: .chest)
        context.insert(custom)
        try context.save()
        let customID: UUID = custom.id

        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())
        try applyWeek(week, in: context)

        let after: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(after.count, 48)
        let stored: Exercise = try XCTUnwrap(after.first { $0.id == customID })
        XCTAssertEqual(stored.name, "Mi ejercicio")

        let links: [RoutineExercise] = try context.fetch(FetchDescriptor<RoutineExercise>())
        XCTAssertFalse(links.contains { $0.exercise?.id == customID })
    }

    // MARK: - D-07

    func testD07CustomEquipmentIsReusedAndNeverOverwritten() throws {
        let context: ModelContext = try makeContext()
        let custom: Exercise = Exercise(
            name: "Elevaciones laterales en polea",
            muscleGroup: .deltoidLateral,
            equipmentType: .dumbbell,
            isCompound: false,
            hasCustomEquipment: true
        )
        context.insert(custom)
        try context.save()

        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())
        try applyWeek(week, in: context)

        let after: [Exercise] = try context.fetch(FetchDescriptor<Exercise>())
        XCTAssertEqual(after.count, 47)
        let stored: Exercise = try XCTUnwrap(after.first { $0.name == "Elevaciones laterales en polea" })
        XCTAssertEqual(stored.equipmentType, .dumbbell)
        XCTAssertTrue(stored.hasCustomEquipment)

        let links: [RoutineExercise] = try context.fetch(FetchDescriptor<RoutineExercise>())
        XCTAssertTrue(links.contains { $0.exercise?.id == stored.id })
    }

    // MARK: - D-08

    func testD08ApplyingTheSamePlanTwiceDoesNotGrowTheLibrary() throws {
        let context: ModelContext = try makeContext()
        MockDataGenerator.seedIfNeeded(context: context)
        let catalog: ExerciseCatalogStore = try TestResources.catalogStore()

        try applyWeek(makeWeek(catalog: catalog), in: context)
        XCTAssertEqual(try exerciseCount(in: context), 105)

        try applyWeek(makeWeek(catalog: catalog), in: context)
        XCTAssertEqual(try exerciseCount(in: context), 105)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineExercise>()), 94)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Routine>()), 2)
    }

    // MARK: - D-09

    func testD09HistorySurvivesTheGeneration() throws {
        let context: ModelContext = try makeContext()
        let exercise: Exercise = Exercise(
            name: "Elevaciones laterales en máquina",
            muscleGroup: .deltoidLateral,
            isCompound: false
        )
        context.insert(exercise)

        let routine: Routine = Routine(name: "RUTINA ANTIGUA", isTemplate: true, source: .manual)
        context.insert(routine)
        let link: RoutineExercise = RoutineExercise(exercise: exercise, sortOrder: 0)
        context.insert(link)
        routine.exercises = [link]

        let session: WorkoutSession = WorkoutSession(
            startDate: Date(timeIntervalSince1970: 1_700_000_000),
            routineName: "RUTINA ANTIGUA"
        )
        context.insert(session)
        let log: WorkoutSetLog = WorkoutSetLog(
            date: Date(timeIntervalSince1970: 1_700_000_100),
            weight: 12.5,
            reps: 10,
            targetRepsMin: 8,
            targetRepsMax: 10,
            isCompleted: true,
            setNumber: 1,
            exercise: exercise,
            session: session
        )
        context.insert(log)
        session.setsCompleted = [log]
        try context.save()

        let exerciseID: UUID = exercise.id
        let routineID: UUID = routine.id
        let sessionID: UUID = session.id

        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())
        try applyWeek(week, in: context)

        let logs: [WorkoutSetLog] = try context.fetch(FetchDescriptor<WorkoutSetLog>())
        XCTAssertEqual(logs.count, 1)
        XCTAssertEqual(logs.first?.exercise?.id, exerciseID)
        XCTAssertEqual(logs.first?.weight, 12.5)
        XCTAssertEqual(logs.first?.reps, 10)

        let sessions: [WorkoutSession] = try context.fetch(FetchDescriptor<WorkoutSession>())
        XCTAssertEqual(sessions.count, 1)
        XCTAssertEqual(sessions.first?.id, sessionID)
        XCTAssertEqual(sessions.first?.routineName, "RUTINA ANTIGUA")
        XCTAssertEqual(sessions.first?.endDate, nil)

        let routines: [Routine] = try context.fetch(FetchDescriptor<Routine>())
        let stored: Routine = try XCTUnwrap(routines.first { $0.id == routineID })
        XCTAssertFalse(stored.isArchived)
        XCTAssertEqual(stored.exercises.count, 1)
        XCTAssertEqual(stored.exercises.first?.exercise?.id, exerciseID)
    }

    // MARK: - D-10

    /// La resolución no recibe el catálogo: trabaja con la semana ya generada y
    /// con la tabla canónica. Aquí la semana se construye desde los datos
    /// inyectados en la prueba, no desde `Bundle.main`.
    func testD10WeekFromInjectedCatalogIsResolvedWithoutTheBundledStore() throws {
        let context: ModelContext = try makeContext()
        let catalog: ExerciseCatalogStore = try TestResources.catalogStore()
        let week: GeneratedWeek = makeWeek(catalog: catalog)

        let result: RoutineApplicationResult = try applyWeek(week, in: context)

        XCTAssertEqual(result.createdRoutineCount, 1)
        XCTAssertEqual(try exerciseCount(in: context), 47)
    }

    // MARK: - D-11

    func testD11SeededRoutinesKeepTheirIdentityAndConfiguration() throws {
        let context: ModelContext = try makeContext()
        let seededID: UUID = UUID(uuidString: "6F0E1A10-0001-4000-8000-000000000001")!
        let exercise: Exercise = Exercise(name: "Press banca plano", muscleGroup: .chest)
        context.insert(exercise)

        let routine: Routine = Routine(id: seededID, name: "PUSH", isTemplate: true, source: .automatic)
        context.insert(routine)
        let link: RoutineExercise = RoutineExercise(
            exercise: exercise,
            defaultSets: 4,
            targetRepsMin: 5,
            targetRepsMax: 7,
            sortOrder: 0,
            restSeconds: 150,
            notes: "Nota del usuario"
        )
        context.insert(link)
        routine.exercises = [link]
        try context.save()

        let week: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())
        try applyWeek(week, in: context)

        let routines: [Routine] = try context.fetch(FetchDescriptor<Routine>())
        let stored: Routine = try XCTUnwrap(routines.first { $0.id == seededID })
        XCTAssertEqual(stored.name, "PUSH")
        XCTAssertEqual(stored.source, .automatic)
        XCTAssertEqual(stored.exercises.count, 1)
        XCTAssertTrue(stored.isArchived)

        let storedLink: RoutineExercise = try XCTUnwrap(stored.exercises.first)
        XCTAssertEqual(storedLink.defaultSets, 4)
        XCTAssertEqual(storedLink.targetRepsMin, 5)
        XCTAssertEqual(storedLink.targetRepsMax, 7)
        XCTAssertEqual(storedLink.restSeconds, 150)
        XCTAssertEqual(storedLink.notes, "Nota del usuario")
        XCTAssertEqual(storedLink.exercise?.id, exercise.id)
    }

    // MARK: - D-18: variante con la misma clave (F31-01)

    /// F31-01: un ejercicio guardado como COMPLEJO frente a una definición del
    /// catálogo que es AISLAMIENTO comparte la clave semántica. La variante debe
    /// **reutilizar** la fila existente y no crear una segunda con la misma
    /// clave. Si apareciera dos veces en el plan, la segunda aparición no puede
    /// convertirse en una ambigüedad artificial.
    ///
    /// Se ejecuta la integración real (`RoutineService.apply` sobre un
    /// `ModelContext`) y se repite la aplicación para comprobar que la
    /// biblioteca no crece.
    func testD18VariantWithTheSameKeyReusesTheStoredExercise() throws {
        let context: ModelContext = try makeContext()

        // «Elevaciones laterales en polea» es AISLAMIENTO en el catálogo. La
        // fila guardada dice COMPLEJO: la firma discrepa en un eje que no
        // bloquea, que es exactamente el caso F31-01.
        let stored: Exercise = Exercise(
            name: "Elevaciones laterales en polea",
            muscleGroup: .deltoidLateral,
            isCompound: true
        )
        context.insert(stored)
        try context.save()
        let storedID: UUID = stored.id

        let baseWeek: GeneratedWeek = makeWeek(catalog: try TestResources.catalogStore())
        let affected: GeneratedExercise = try XCTUnwrap(
            baseWeek.sessions.first?.exercises.first { (exercise: GeneratedExercise) -> Bool in
                return exercise.name == "Elevaciones laterales en polea"
            }
        )
        XCTAssertFalse(affected.isCompound, "El catálogo debe declararla como aislamiento")

        // Segunda aparición en otra sesión: es la que convertía la variante en
        // una ambigüedad artificial al crear una fila nueva.
        let repeatedSession: GeneratedSession = GeneratedSession(
            id: "1-test",
            index: 1,
            routine: .legs,
            variantSuffix: "B",
            name: "SESIÓN REPETIDA",
            exercises: [affected]
        )
        let week: GeneratedWeek = GeneratedWeek(
            w: baseWeek.w,
            l: baseWeek.l,
            u: baseWeek.u,
            splitExpression: baseWeek.splitExpression,
            sessions: baseWeek.sessions + [repeatedSession],
            notices: baseWeek.notices,
            limitations: baseWeek.limitations
        )

        let result: RoutineApplicationResult = try applyWeek(week, in: context)

        // 47 ejercicios (46 creados + 1 reutilizado), no 48.
        XCTAssertEqual(result.createdRoutineCount, 2)
        XCTAssertEqual(try exerciseCount(in: context), 47)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineExercise>()), 48)

        // Una sola identidad persistida, con su UUID y su clasificación.
        let withName: [Exercise] = try context.fetch(FetchDescriptor<Exercise>()).filter {
            (exercise: Exercise) -> Bool in
            return exercise.name == "Elevaciones laterales en polea"
        }
        XCTAssertEqual(withName.count, 1)
        let persisted: Exercise = try XCTUnwrap(withName.first)
        XCTAssertEqual(persisted.id, storedID)
        XCTAssertTrue(persisted.isCompound, "La reutilización no puede sobrescribir la fila")

        // Las dos apariciones del plan enlazan la misma identidad.
        let links: [RoutineExercise] = try context.fetch(FetchDescriptor<RoutineExercise>()).filter {
            (link: RoutineExercise) -> Bool in
            return link.exercise?.id == storedID
        }
        XCTAssertEqual(links.count, 2)

        // Segunda aplicación del mismo plan: la biblioteca sigue igual y no
        // aparece ninguna ambigüedad.
        let secondResult: RoutineApplicationResult = try applyWeek(week, in: context)
        XCTAssertEqual(secondResult.createdRoutineCount, 2)
        XCTAssertEqual(try exerciseCount(in: context), 47)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RoutineExercise>()), 96)
        XCTAssertEqual(try routineCount(in: context), 4)
    }

}
