import Foundation
import SwiftData

/// Aplica el plan de organización elegido en el onboarding o en
/// Ajustes → Cambiar rutina.
///
/// Reglas de protección de datos:
/// - Nunca elimina rutinas ni ejercicios del catálogo.
/// - Solo se archivan (`isArchived`) rutinas activas: las generadas en el
///   onboarding y, al cambiar la organización desde Ajustes, todas las
///   activas. Ninguna rutina tiene un trato especial por su UUID. Nunca se
///   borran, así que las sesiones históricas mantienen sus referencias.
/// - Las sesiones, series, pesos y récords no se tocan.
/// - Todo se guarda en una única transacción: ante un error se hace `rollback`
///   y la app se queda exactamente como estaba.
///
/// `replacesOrganization` solo se usa desde Ajustes → Cambiar rutina: la
/// organización actual se sustituye entera, así que también dejan de estar
/// activas sus rutinas manuales y las cinco personales. Las rutinas nunca se
/// borran y el historial sigue apuntando a ellas.
enum RoutineService {

    /// Motivos por los que la generación no puede decidir qué ejercicio enlazar.
    ///
    /// Todos detienen el plan antes de guardar nada: ni se elige un candidato al
    /// azar ni se crea un tercer ejercicio para tapar el problema. El mensaje se
    /// muestra con el mecanismo de errores que ya existe.
    enum ExerciseResolutionError: LocalizedError, Equatable {
        case ambiguousExerciseMatch(exercise: String, candidates: Int)
        case conflictingExerciseMatch(exercise: String, detail: String)
        /// La definición es una variante de una fila guardada con la misma
        /// clave, pero no hay un único candidato al que atribuirla, o la
        /// diferencia no es la única que se admite como variante.
        case unresolvedVariant(exercise: String, detail: String)
        /// La tabla decidió reutilizar un UUID que no está en la biblioteca. Es
        /// una inconsistencia entre la decisión y la lista de ejercicios: se
        /// detiene el plan sin crear nada.
        case missingReusableExercise(exercise: String, identifier: UUID)

        var errorDescription: String? {
            switch self {
            case .ambiguousExerciseMatch(let exercise, let candidates):
                return "No se puede generar la rutina: «\(exercise)» coincide con \(candidates) ejercicios de tu biblioteca. Resuelve el duplicado antes de continuar."
            case .conflictingExerciseMatch(let exercise, let detail):
                return "No se puede generar la rutina: «\(exercise)» contradice la clasificación guardada (\(detail)). No se ha modificado nada."
            case .unresolvedVariant(let exercise, let detail):
                return "No se puede generar la rutina: «\(exercise)» es una variante de un ejercicio de tu biblioteca y no se ha podido identificar cuál (\(detail)). No se ha modificado nada."
            case .missingReusableExercise(let exercise, let identifier):
                return "No se puede generar la rutina: «\(exercise)» debía enlazar un ejercicio de tu biblioteca que ya no está disponible (\(identifier.uuidString)). No se ha modificado nada."
            }
        }
    }

    /// Resultado de intentar eliminar una rutina desde la interfaz.
    enum DeletionPolicy: Equatable {
        /// Se puede borrar: no está referenciada por un plan.
        case delete
        /// Está referenciada por un plan asistido (activo o histórico). Se
        /// archiva para no dejar referencias huérfanas.
        case archiveReferenced
    }

    /// Decide qué hacer antes de borrar una rutina. La comprobación de planes
    /// incluye también los históricos: `AssistedWeekPlan` guarda sus referencias
    /// por UUID y no debe quedar apuntando a una rutina inexistente.
    static func deletionPolicy(for routine: Routine, context: ModelContext) -> DeletionPolicy {
        let plans: [AssistedWeekPlan]
        do {
            plans = try context.fetch(FetchDescriptor<AssistedWeekPlan>())
        } catch {
            // Ante un error de lectura no se borra: se archiva de forma
            // conservadora para no romper una referencia que no se ha podido
            // comprobar.
            print("[Persistence] No se pudieron comprobar los planes asistidos: \(error)")
            return .archiveReferenced
        }

        for plan in plans {
            if plan.days.contains(where: { (day: AssistedWeekDayRecord) -> Bool in
                return day.routineID == routine.id
            }) {
                return .archiveReferenced
            }

            // Un plan con datos ilegibles también se considera una posible
            // referencia: nunca se borra una rutina sobre una comprobación
            // incompleta.
            if !plan.daysData.isEmpty && plan.days.isEmpty {
                return .archiveReferenced
            }
        }

        return .delete
    }

    // MARK: - Aplicación del plan

    static func apply(
        plan: RoutinePlanDraft,
        preferences: OnboardingPreferences,
        context: ModelContext,
        generatedWeek: GeneratedWeek? = nil,
        assistedWeek: AssistedWeekDraft? = nil,
        replacesOrganization: Bool = false
    ) throws -> RoutineApplicationResult {
        guard let mode = plan.mode else {
            throw RoutineConfigurationError.missingOrganizationMode
        }

        guard preferences.hasValidEquipment else {
            throw RoutineConfigurationError.emptyPlateSelection
        }

        let previousAutosave: Bool = context.autosaveEnabled
        context.autosaveEnabled = false

        var archivedCount: Int = 0
        var createdCount: Int = 0

        do {
            switch mode {
            case .later:
                // Terminar la configuración sin rutinas: no se archiva, no se
                // desactiva ningún plan y no se crea ninguna rutina. Solo se
                // guardan las preferencias y la modalidad elegida.
                break

            case .createOwn:
                archivedCount = try archiveActiveRoutines(context: context, replacesOrganization: replacesOrganization)
                try deactivateAssistedWeekPlans(context: context)
                createdCount = try createEmptyRoutines(plan: plan, context: context)

            case .automatic:
                guard let week = generatedWeek else {
                    throw RoutineConfigurationError.missingGeneratedPlan
                }
                archivedCount = try archiveActiveRoutines(context: context, replacesOrganization: replacesOrganization)
                try deactivateAssistedWeekPlans(context: context)
                createdCount = try createGeneratedRoutines(
                    week: week,
                    source: .automatic,
                    context: context
                ).count

            case .templates:
                guard let assistedWeek else {
                    throw RoutineConfigurationError.missingAssistedWeek
                }
                guard assistedWeek.days.count == AssistedWeekday.allCases.count else {
                    throw RoutineConfigurationError.missingAssistedWeek
                }

                // Se archiva el plan anterior: en el onboarding solo el
                // generado (automático o asistido); al cambiar la organización,
                // todas las rutinas activas.
                archivedCount = try archiveActiveRoutines(context: context, replacesOrganization: replacesOrganization)
                let routines: [Routine] = try createGeneratedRoutines(
                    week: assistedWeek.week,
                    source: .assisted,
                    context: context
                )
                createdCount = routines.count
                try createAssistedWeekPlan(
                    draft: assistedWeek,
                    routines: routines,
                    context: context
                )
            }

            try context.save()
        } catch let resolutionError as ExerciseResolutionError {
            // Se conserva el motivo concreto (ambigüedad o conflicto) en lugar
            // de envolverlo en un mensaje genérico: la pantalla ya muestra su
            // `errorDescription` y la prueba comprueba el caso exacto.
            context.rollback()
            context.autosaveEnabled = previousAutosave
            throw resolutionError
        } catch let configurationError as RoutineConfigurationError {
            context.rollback()
            context.autosaveEnabled = previousAutosave
            throw configurationError
        } catch {
            context.rollback()
            context.autosaveEnabled = previousAutosave

            if let localized = error as? LocalizedError, let message = localized.errorDescription {
                throw RoutineConfigurationError.generationFailed(message)
            }
            throw RoutineConfigurationError.persistenceFailed
        }

        context.autosaveEnabled = previousAutosave

        // Los ajustes y la modalidad se escriben solo después de que el plan
        // esté guardado en disco.
        OnboardingService.applyPreferences(preferences)
        storePlan(plan, mode: mode)

        if mode == .automatic, let week = generatedWeek {
            storeAutomaticConfiguration(week)
        }

        return RoutineApplicationResult(
            mode: mode,
            archivedRoutineCount: archivedCount,
            createdRoutineCount: createdCount
        )
    }

    // MARK: - Archivado

    /// Archiva las rutinas del plan activo. No las borra: el historial de
    /// sesiones sigue apuntando a sus IDs.
    ///
    /// En el onboarding solo se archivan las generadas: las manuales se
    /// conservan aunque estén activas y la rutina temporal del entreno libre
    /// (`isTemplate == false`) nunca se archiva. `source == .manual` es también
    /// el valor seguro para filas antiguas sin procedencia.
    ///
    /// Al cambiar la organización desde Ajustes (`replacesOrganization`) se
    /// archivan todas las rutinas activas, incluidas las manuales. Ninguna
    /// rutina queda excluida por su UUID: solo se desactivan y sus datos y su
    /// historial permanecen.
    private static func archiveActiveRoutines(context: ModelContext, replacesOrganization: Bool) throws -> Int {
        let routines: [Routine] = try context.fetch(FetchDescriptor<Routine>())
        var archived: Int = 0

        for routine in routines where routine.isActivePlanRoutine {
            if !replacesOrganization && routine.source == .manual {
                continue
            }
            routine.isArchived = true
            archived += 1
        }

        return archived
    }

    /// Archiva las rutinas activas y desactiva el plan asistido vigente para
    /// sustituir la organización por un split importado.
    ///
    /// Es la misma lógica de `apply(...)` con `replacesOrganization`, pero sin
    /// crear rutinas, sin tocar ajustes y **sin guardar**: el llamador controla
    /// la transacción completa. No borra nada y no protege ningún UUID.
    @discardableResult
    static func archiveActiveRoutinesForOrganizationReplacement(
        context: ModelContext
    ) throws -> Int {
        let archived: Int = try archiveActiveRoutines(context: context, replacesOrganization: true)
        try deactivateAssistedWeekPlans(context: context)
        return archived
    }

    // MARK: - Creación manual

    /// Borrador de rutina vacía para el botón «+» y el estado vacío de la
    /// lista. No se inserta en el contexto: el editor la guarda al confirmar.
    /// Funciona igual con la lista vacía, donde el orden es 0.
    static func makeManualDraftRoutine(after routines: [Routine]) -> Routine {
        let nextOrder: Int = (routines.map(\.sortOrder).max() ?? -1) + 1
        return Routine(
            name: "Nueva rutina",
            isTemplate: true,
            sortOrder: nextOrder,
            exercises: [],
            source: .manual
        )
    }

    // MARK: - Creación de estructuras vacías

    private static func createEmptyRoutines(plan: RoutinePlanDraft, context: ModelContext) throws -> Int {
        let count: Int = plan.clampedRoutineCount

        for index in 0..<count {
            let routine: Routine = Routine(
                name: plan.routineName(at: index),
                isTemplate: true,
                sortOrder: index,
                exercises: [],
                source: .manual
            )
            context.insert(routine)
        }

        return count
    }

    // MARK: - Creación de la semana generada

    /// Crea una rutina por sesión con sus ejercicios, series, repeticiones y
    /// descansos del catálogo.
    ///
    /// La biblioteca se lee una sola vez por aplicación del plan y cada
    /// ejercicio generado se resuelve con `ExerciseReferenceResolver`. Nunca se
    /// elige un candidato por posición, orden de lectura ni último elemento.
    private static func createGeneratedRoutines(
        week: GeneratedWeek,
        source: RoutineSource,
        context: ModelContext
    ) throws -> [Routine] {
        var library: ExerciseLibrary = try makeLibrary(in: context)

        var routines: [Routine] = []

        for session in week.sessions {
            let routine: Routine = Routine(
                name: session.name,
                isTemplate: true,
                sortOrder: session.index,
                exercises: [],
                source: source
            )
            context.insert(routine)
            routines.append(routine)

            var links: [RoutineExercise] = []

            for (order, generated) in session.exercises.enumerated() {
                let exercise: Exercise = try resolveExercise(
                    generated,
                    library: &library,
                    context: context
                )

                let link: RoutineExercise = RoutineExercise(
                    exercise: exercise,
                    defaultSets: generated.sets,
                    targetRepsMin: generated.repsMin,
                    targetRepsMax: generated.repsMax,
                    sortOrder: order,
                    defaultWeight: 0.0,
                    restSeconds: generated.restSeconds,
                    notes: generated.notes,
                    hasCustomRest: false
                )
                context.insert(link)
                links.append(link)
            }

            routine.exercises = links
        }

        return routines
    }

    private static func createAssistedWeekPlan(
        draft: AssistedWeekDraft,
        routines: [Routine],
        context: ModelContext
    ) throws {
        try deactivateAssistedWeekPlans(context: context)

        var records: [AssistedWeekDayRecord] = []

        for day in draft.days {
            if day.isRest {
                records.append(
                    AssistedWeekDayRecord(
                        weekdayIndex: day.weekday.rawValue,
                        isRest: true,
                        routineID: nil,
                        routineName: "Descanso",
                        variantSuffix: "",
                        sessionIndex: nil
                    )
                )
                continue
            }

            guard let sessionIndex = day.sessionIndex,
                  sessionIndex >= 0,
                  sessionIndex < draft.week.sessions.count,
                  sessionIndex < routines.count else {
                throw RoutineConfigurationError.persistenceFailed
            }

            let session: GeneratedSession = draft.week.sessions[sessionIndex]
            records.append(
                AssistedWeekDayRecord(
                    weekdayIndex: day.weekday.rawValue,
                    isRest: false,
                    routineID: routines[sessionIndex].id,
                    routineName: session.name,
                    variantSuffix: session.variantSuffix,
                    sessionIndex: sessionIndex
                )
            )
        }

        guard records.count == AssistedWeekday.allCases.count,
              Set(records.map(\.weekdayIndex)).count == AssistedWeekday.allCases.count else {
            throw RoutineConfigurationError.missingAssistedWeek
        }

        let plan: AssistedWeekPlan = AssistedWeekPlan(days: records)
        context.insert(plan)
    }

    /// Un plan semanal solo puede estar activo si la modalidad vigente es el
    /// constructor asistido. Al aplicar un plan automático o manual se conserva
    /// el registro histórico, pero deja de estar activo.
    private static func deactivateAssistedWeekPlans(context: ModelContext) throws {
        // Un fallo de lectura se propaga: si no, un plan asistido anterior
        // seguiría marcado como activo sin aviso.
        let plans: [AssistedWeekPlan] = try PersistenceRead.fetchAllIfRegistered(
            FetchDescriptor<AssistedWeekPlan>(),
            in: context
        )
        for plan in plans where plan.isActivePlan {
            plan.isActivePlan = false
        }
    }

    // MARK: - Biblioteca y tabla de decisión

    /// Biblioteca leída una sola vez por aplicación del plan: los candidatos que
    /// compara el resolutor y la fila real de cada UUID para poder enlazarla.
    private struct ExerciseLibrary {
        var candidates: [CandidateExercise] = []
        var exercisesByID: [UUID: Exercise] = [:]

        mutating func add(_ exercise: Exercise) {
            exercisesByID[exercise.id] = exercise
            candidates.append(RoutineService.candidate(for: exercise))
        }
    }

    /// Acción de la tabla de decisión de F3.1 para un resultado del resolutor.
    ///
    /// No conoce SwiftData: la ejecuta `resolveExercise`. Existe para que la
    /// tabla se lea en un único sitio y se pueda probar sin persistencia.
    enum ExerciseLinkAction: Equatable {
        /// Reutilizar un ejercicio ya guardado.
        case reuse(UUID)
        /// Crear un ejercicio nuevo con la definición del catálogo.
        case create
        /// Detener la generación: varios ejercicios compiten por la misma clave.
        case stopAmbiguous(candidates: Int)
        /// Detener la generación: la referencia contradice la fila guardada.
        case stopConflict(detail: String)
        /// Detener la generación: la definición es una variante de una fila con
        /// la misma clave, pero no hay un único candidato identificable. Crear
        /// otra fila con esa clave dejaría un duplicado que el resto del sistema
        /// no puede distinguir.
        case stopUnresolvedVariant(detail: String)
    }

    /// Tabla de decisión única de F3.1.
    ///
    /// Solo `.uuidMatch` y un `.candidate` único **con clave semántica
    /// coincidente** autorizan a reutilizar. El nombre, el alias y la familia de
    /// movimiento son evidencias de búsqueda, no pruebas de identidad. Una
    /// referencia que declara un UUID no encontrado no se sustituye por una
    /// coincidencia semántica. Ambigüedad y conflicto detienen el plan.
    ///
    /// Una `.variant` (coincidencia con diferencias en ejes que no bloquean)
    /// nunca crea: si hay un único candidato con la misma clave se reutiliza sin
    /// tocarlo, y si no lo hay se detiene. Ver `variantAction`.
    ///
    /// - Parameter candidates: la biblioteca tal como está **antes** de crear
    ///   nada. Solo se usa para confirmar la clave del candidato de una
    ///   variante.
    static func action(
        for resolution: ExerciseReferenceResolution,
        reference: ExerciseReference,
        candidates: [CandidateExercise]
    ) -> ExerciseLinkAction {
        switch resolution {
        case .uuidMatch(let match):
            return .reuse(match.exerciseID)
        case .candidate(let match):
            // `.referenceKeyEqual` solo lo aporta el canal de clave: una
            // coincidencia de nombre, alias o familia nunca lo incluye.
            guard reference.uuid == nil,
                  match.reasons.contains(.referenceKeyEqual) else {
                return .create
            }
            return .reuse(match.candidateID)
        case .variant(let match):
            return variantAction(match, reference: reference, candidates: candidates)
        case .none, .insufficientInformation:
            return .create
        case .ambiguous(let match):
            return .stopAmbiguous(candidates: match.candidateIDs.count)
        case .conflict(let conflict):
            return .stopConflict(detail: conflictDescription(conflict))
        }
    }

    /// Decisión para una coincidencia con diferencias en ejes no bloqueantes.
    ///
    /// La variante comparte la clave semántica con el candidato. Crear una fila
    /// nueva dejaría **dos ejercicios que el resto del sistema no puede
    /// distinguir** (volumen, récords y GHOST se repartirían entre dos UUID) y
    /// convertiría la siguiente resolución en una ambigüedad artificial. Por eso
    /// solo hay dos salidas:
    ///
    /// - **Reutilizar** el único candidato cuya clave coincide con la de la
    ///   referencia. No se escribe nada en él: nombre, complejo/aislamiento,
    ///   equipamiento, músculos, procedencia e historial se conservan tal cual, y
    ///   la diferencia con la definición no se arrastra al ejercicio guardado.
    /// - **Detener** en cualquier otro caso: un UUID declarado que no está en la
    ///   biblioteca, una referencia sin clave, cero candidatos o varios.
    private static func variantAction(
        _ match: VariantMatch,
        reference: ExerciseReference,
        candidates: [CandidateExercise]
    ) -> ExerciseLinkAction {
        // Una referencia que declara un UUID no encontrado no se sustituye por
        // una coincidencia semántica (misma regla que en `.candidate`).
        guard reference.uuid == nil else {
            return .stopUnresolvedVariant(
                detail: "declara un identificador que no está en la biblioteca y su clave coincide con otro ejercicio"
            )
        }

        guard let key: String = semanticKey(reference.referenceKey) else {
            return .stopUnresolvedVariant(
                detail: "no declara una clave semántica con la que confirmar el ejercicio"
            )
        }

        guard match.candidateIDs.count == 1 else {
            return .stopUnresolvedVariant(
                detail: "la variante afecta a \(match.candidateIDs.count) ejercicios"
            )
        }

        // La diferencia tiene que estar declarada. Una lista vacía no es una
        // coincidencia válida: si el resolutor dice «variante», tiene que decir
        // por qué. Y solo se admite el eje COMPLEJO/AISLAMIENTO: cualquier otra
        // diferencia se detiene, porque no hay una regla de negocio que la
        // autorice y una variante no puede convertirse en barra libre.
        guard !match.differences.isEmpty else {
            return .stopUnresolvedVariant(
                detail: "no indica ninguna diferencia que justifique tratarla como variante"
            )
        }

        let unexpected: [ReferenceFeature] = match.differences
            .map { (comparison: FeatureComparison) -> ReferenceFeature in comparison.feature }
            .filter { (feature: ReferenceFeature) -> Bool in feature != .exerciseType }

        guard unexpected.isEmpty else {
            let labels: String = Set(unexpected)
                .map { (feature: ReferenceFeature) -> String in featureLabel(feature) }
                .sorted()
                .joined(separator: ", ")
            return .stopUnresolvedVariant(
                detail: "la diferencia afecta a características que no se admiten como variante (\(labels))"
            )
        }

        let confirmed: [CandidateExercise] = candidates.filter { (candidate: CandidateExercise) -> Bool in
            return candidate.id == match.candidateIDs[0]
                && semanticKey(candidate.referenceKey) == key
        }

        guard let candidate: CandidateExercise = confirmed.first else {
            return .stopUnresolvedVariant(
                detail: "no se ha encontrado el ejercicio con la misma clave semántica"
            )
        }

        // La variante no se propaga: el ejercicio guardado conserva sus datos.
        return .reuse(candidate.id)
    }

    /// Clave semántica comparable. Se recorta igual que en el resolutor y una
    /// cadena vacía no cuenta como clave.
    private static func semanticKey(_ text: String?) -> String? {
        guard let text else { return nil }
        let value: String = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// Detalle del conflicto en castellano y con los dos valores: nunca solo el
    /// nombre de un `case`.
    private static func conflictDescription(_ conflict: SignatureConflict) -> String {
        let detail: String = conflict.conflicts
            .prefix(2)
            .map { (comparison: FeatureComparison) -> String in
                let label: String = featureLabel(comparison.feature)
                return "\(label): referencia «\(comparison.referenceDescription)», biblioteca «\(comparison.candidateDescription)»"
            }
            .joined(separator: "; ")
        return detail.isEmpty ? "datos contradictorios" : detail
    }

    private static func featureLabel(_ feature: ReferenceFeature) -> String {
        switch feature {
        case .uuid:
            return "identificador"
        case .referenceKey:
            return "clave de referencia"
        case .name:
            return "nombre"
        case .alias:
            return "alias"
        case .primaryMuscle:
            return "músculo principal"
        case .movementFamily:
            return "familia de movimiento"
        case .movementPattern:
            return "patrón de movimiento"
        case .exerciseType:
            return "tipo de ejercicio"
        case .equipment:
            return "equipamiento"
        case .grip:
            return "agarre"
        case .gripWidth:
            return "anchura del agarre"
        case .attachment:
            return "accesorio"
        case .laterality:
            return "lateralidad"
        case .loadingUnit:
            return "unidad de registro"
        }
    }

    private static func makeLibrary(in context: ModelContext) throws -> ExerciseLibrary {
        var library: ExerciseLibrary = ExerciseLibrary()
        for exercise in try context.fetch(FetchDescriptor<Exercise>()) {
            library.add(exercise)
        }
        return library
    }

    // MARK: - Conversión al resolutor

    /// Vista ligera de una fila persistida.
    ///
    /// No se pasa el músculo principal: puede ser una clasificación manual del
    /// usuario (`ExerciseMuscleProvenance`) y no debe convertirse en un
    /// conflicto. El equipamiento sí se compara, pero solo cuando la fila tiene
    /// una clasificación real (`.pendingClassification` es «sin dato»).
    private static func candidate(for exercise: Exercise) -> CandidateExercise {
        return CandidateExercise(
            id: exercise.id,
            name: exercise.name,
            aliases: [],
            referenceKey: ExerciseAliasCatalog.canonicalKey(for: exercise.name),
            primaryMuscle: nil,
            secondaryMuscles: [],
            signature: VariantSignature(
                exerciseType: .declared(exercise.isCompound ? .compound : .isolation),
                equipment: exercise.equipmentType == .pendingClassification
                    ? .unknown
                    : .declared(exercise.equipmentType)
            )
        )
    }

    /// Vista ligera de una definición del catálogo.
    ///
    /// No hay UUID: `ExerciseCatalog.json` no los tiene y no se inventan. El
    /// equipamiento se marca como inferido porque sale de una regla sobre el
    /// nombre; un dato inferido nunca declara un conflicto.
    private static func reference(for generated: GeneratedExercise) -> ExerciseReference {
        return ExerciseReference(
            uuid: nil,
            referenceKey: ExerciseAliasCatalog.canonicalKey(for: generated.name),
            name: generated.name,
            aliases: [],
            primaryMuscle: generated.primaryMuscles.first,
            secondaryMuscles: generated.secondaryMuscles,
            signature: VariantSignature(
                exerciseType: .declared(generated.isCompound ? .compound : .isolation),
                equipment: equipmentReference(generated.equipment)
            ),
            source: .exerciseCatalogJSON
        )
    }

    private static func equipmentReference(_ equipment: EquipmentType) -> ReferenceValue<EquipmentType> {
        return equipment == .pendingClassification ? .unknown : .inferred(equipment)
    }

    // MARK: - Resolución

    /// Decide el ejercicio guardado que corresponde a una definición generada y
    /// lo crea solo cuando la tabla de decisión lo autoriza.
    ///
    /// La biblioteca crece con lo creado para que un mismo ejercicio repetido en
    /// dos sesiones del plan no se duplique.
    private static func resolveExercise(
        _ generated: GeneratedExercise,
        library: inout ExerciseLibrary,
        context: ModelContext
    ) throws -> Exercise {
        let reference: ExerciseReference = reference(for: generated)
        let resolution: ExerciseReferenceResolution = ExerciseReferenceResolver.resolve(
            reference: reference,
            candidates: library.candidates
        )

        switch action(
            for: resolution,
            reference: reference,
            candidates: library.candidates
        ) {
        case .reuse(let identifier):
            // La tabla ha decidido reutilizar un UUID concreto. Si no está en la
            // biblioteca, la decisión y la lista se contradicen: se detiene el
            // plan en lugar de crear otra fila y ocultar la inconsistencia.
            guard let existing: Exercise = library.exercisesByID[identifier] else {
                throw ExerciseResolutionError.missingReusableExercise(
                    exercise: generated.name,
                    identifier: identifier
                )
            }
            return existing
        case .create:
            return try createExercise(from: generated, library: &library, context: context)
        case .stopAmbiguous(let candidates):
            throw ExerciseResolutionError.ambiguousExerciseMatch(
                exercise: generated.name,
                candidates: candidates
            )
        case .stopConflict(let detail):
            throw ExerciseResolutionError.conflictingExerciseMatch(
                exercise: generated.name,
                detail: detail
            )
        case .stopUnresolvedVariant(let detail):
            throw ExerciseResolutionError.unresolvedVariant(
                exercise: generated.name,
                detail: detail
            )
        }
    }

    private static func createExercise(
        from generated: GeneratedExercise,
        library: inout ExerciseLibrary,
        context: ModelContext
    ) throws -> Exercise {
        guard let primary: MuscleGroup = generated.primaryMuscles.first else {
            throw RoutineGenerationError.unmappedPrimaryMuscle(exercise: generated.name, raw: "")
        }

        let exercise: Exercise = Exercise(
            name: generated.name,
            muscleGroup: primary,
            equipmentType: generated.equipment,
            requiresStraps: generated.requiresStraps,
            targetRepsMin: generated.repsMin,
            targetRepsMax: generated.repsMax,
            defaultRestCondition: .timer(seconds: generated.restSeconds),
            isCompound: generated.isCompound,
            primaryMuscles: generated.primaryMuscles,
            secondaryMuscles: generated.secondaryMuscles,
            notes: generated.notes,
            trackingMode: .reps,
            catalogPrimaryMusclesText: generated.primaryMuscleText,
            catalogSecondaryMusclesText: generated.secondaryMuscleText
        )

        context.insert(exercise)
        // Procede del catálogo (`GeneratedExercise`): el tipo ya está confirmado.
        if ExerciseClassificationMark.isAvailable(in: context) {
            context.insert(ExerciseClassificationMark(exerciseID: exercise.id))
        }
        library.add(exercise)
        return exercise
    }

    // MARK: - Persistencia de la modalidad

    static func storePlan(_ plan: RoutinePlanDraft, mode: RoutineOrganizationMode) {
        let defaults: UserDefaults = UserDefaults.standard
        defaults.set(mode.rawValue, forKey: UserSettingsManager.routineOrganizationModeKey)
        defaults.set(plan.clampedRoutineCount, forKey: UserSettingsManager.ownRoutineCountKey)
    }

    /// Guarda los parámetros y el split elegidos para poder mostrarlos en
    /// ajustes y auditorías posteriores.
    static func storeAutomaticConfiguration(_ week: GeneratedWeek) {
        let defaults: UserDefaults = UserDefaults.standard
        defaults.set(week.w, forKey: UserSettingsManager.automaticSplitDaysKey)
        defaults.set(week.l, forKey: UserSettingsManager.automaticSplitLegsKey)
        defaults.set(week.u, forKey: UserSettingsManager.automaticSplitUpperKey)
        defaults.set(week.splitExpression, forKey: UserSettingsManager.automaticSplitExpressionKey)
    }
}
