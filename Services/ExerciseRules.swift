import Foundation

/// Centraliza las reglas de selección y orden de los ejercicios del catálogo.
/// Ni las vistas ni `RoutineGenerator` duplican estas decisiones.
enum ExerciseRules {
    // MARK: - Orden

    /// Complejos primero y, dentro de cada grupo, orden alfabético.
    /// También elimina duplicados exactos por nombre normalizado.
    static func orderedExercises(from records: [CatalogExerciseRecord]) -> [CatalogExerciseRecord] {
        var seen: Set<String> = []
        var unique: [CatalogExerciseRecord] = []

        for record in records {
            let key: String = normalizedName(record.name)
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            unique.append(record)
        }

        let compound: [CatalogExerciseRecord] = unique
            .filter { (record: CatalogExerciseRecord) -> Bool in
                return record.isCompound
            }
            .sorted { (first: CatalogExerciseRecord, second: CatalogExerciseRecord) -> Bool in
                return normalizedName(first.name) < normalizedName(second.name)
            }

        let isolation: [CatalogExerciseRecord] = unique
            .filter { (record: CatalogExerciseRecord) -> Bool in
                return !record.isCompound
            }
            .sorted { (first: CatalogExerciseRecord, second: CatalogExerciseRecord) -> Bool in
                return normalizedName(first.name) < normalizedName(second.name)
            }

        return compound + isolation
    }

    /// Clave de comparación usada por las migraciones, las búsquedas y la
    /// ficha del ejercicio: minúsculas y sin acentos, sin recortar nada más.
    /// Se mantiene aquí para que las cuatro copias anteriores no divergan.
    static func comparisonKey(_ text: String) -> String {
        let lowered: String = text.lowercased()
        return lowered.folding(options: .diacriticInsensitive, locale: Locale(identifier: "es_ES"))
    }

    static func normalizedName(_ name: String) -> String {
        let folded: String = name.folding(
            options: [.diacriticInsensitive, .caseInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )

        let collapsed: String = folded.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        )

        return collapsed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Equipamiento

    /// El Excel no contiene una columna de equipamiento. Solo se asigna un tipo
    /// cuando el nombre aporta evidencia explícita. «Máquina», sin más detalle,
    /// no permite distinguir selectorizada de discos, así que queda como
    /// `pendingClassification` en lugar de aproximarse a un tipo no confirmado.
    ///
    /// Evidencia aceptada:
    /// - `multipower` → Multipower.
    /// - `polea`, `cable`, `gironda`, `jalón`, `face pull` → Poleas.
    /// - `mancuerna` → Mancuernas.
    /// - `barra Z` → Barra EZ.
    /// - `barra olímpica` explícita → Barra olímpica.
    /// - `barra fija` explícita → Barra fija.
    /// - `barra` sin más detalle → Barra estándar.
    /// - `prensa` → máquina de discos (la prensa se carga con discos).
    /// - `peso corporal` → peso corporal.
    ///
    /// `paralelas` no basta para barra fija: «Fondos en paralelas lastrados»
    /// queda pendiente porque el modelo no representa el lastre añadido.
    ///
    /// Las máquinas selectorizadas solo se asignan desde una lista explícita de
    /// ejercicios cuyo formato habitual integra la pila de discos. La palabra
    /// «máquina» por sí sola no basta: hack, pendular, isolateral, Scott, hip
    /// thrust y las máquinas convergentes pueden ser de discos.
    static func equipment(for name: String) -> EquipmentType {
        let normalized: String = normalizedName(name)

        if selectorizedMachineNames.contains(normalized) {
            return .selectorizedMachine
        }
        if normalized.contains("multipower") {
            return .smithMachine
        }
        if normalized.contains("barra z") {
            return .ezBar
        }
        if normalized.contains("barra olimpica") {
            return .olympicBar
        }
        if normalized.contains("barra fija") {
            return .fixedBar
        }
        if normalized.contains("mancuerna") {
            return .dumbbell
        }
        if normalized.contains("polea") || normalized.contains("cable") || normalized.contains("gironda")
            || normalized.contains("jalon") || normalized.contains("face pull") {
            return .cable
        }
        if normalized.contains("prensa") {
            return .plateLoadedMachine
        }
        if normalized.contains("barra") {
            return .standardBar
        }
        if normalized.contains("peso corporal") {
            return .bodyweight
        }

        return .pendingClassification
    }

    /// Nombres del catálogo que identifican máquinas de pila integrada. Se
    /// revisó una a una la lista de pendientes; no es una regla por la palabra
    /// «máquina». Las que admiten versión de discos permanecen pendientes.
    private static let selectorizedMachineNames: Set<String> = [
        "abduccion de cadera en maquina",
        "aductores en maquina",
        "aperturas en maquina contractora (peck deck)",
        "curl femoral sentado",
        "curl femoral tumbado",
        "elevaciones laterales en maquina",
        "elevacion de talones de pie en maquina",
        "elevacion de talones sentado en maquina",
        "extension de cuadriceps en maquina",
        "press de hombro en maquina"
    ]

    // MARK: - Músculos

    /// Convierte el texto libre del catálogo en un grupo de la app.
    /// `Estabilizadores`, `Manguito`, `Serrato` y `Cabeza lateral y medial` no
    /// tienen equivalente seguro y devuelven `nil`.
    static func muscle(for raw: String) -> MuscleGroup? {
        let text: String = normalizedName(raw)
        guard !text.isEmpty else { return nil }

        if text.contains("pecho") {
            return .chest
        }
        if text.contains("lumbar") || text.contains("erectores") {
            return .lowerBack
        }
        // El hombro es un único músculo con tres porciones. El token concreto
        // decide la porción; «hombro» sin más resuelve la identidad general.
        if text.contains("hombro lateral") || text.contains("hombro medio")
            || text.contains("deltoides lateral") || text.contains("deltoides medio") {
            return .deltoidLateral
        }
        if text.contains("hombro anterior") || text.contains("deltoides anterior")
            || text.contains("deltoides frontal") {
            return .deltoidAnterior
        }
        if text.contains("hombro posterior") || text.contains("deltoides posterior")
            || text.contains("deltoides espinal") {
            return .deltoidPosterior
        }
        if text.contains("hombro") || text.contains("deltoides") {
            return .shoulder
        }
        if text.contains("trapecio") || text.contains("romboide") || text.contains("elevador") {
            return .upperBack
        }
        if text.contains("dorsal") || text.contains("redondo") {
            return .lats
        }
        if text.contains("espalda") {
            return .upperBack
        }
        // Piernas antes que brazos para que «bíceps femoral» sea isquios.
        if text.contains("cuadriceps") || text.contains("recto femoral") {
            return .quads
        }
        if text.contains("isquio") {
            return .hamstrings
        }
        if text.contains("gluteo") {
            return .glutes
        }
        if text.contains("aductor") {
            return .adductors
        }
        if text.contains("gemelo") || text.contains("gastrocnemio") || text.contains("soleo") {
            return .calves
        }
        // El braquial tiene nombre propio; «braquiorradial» no lo contiene.
        if text.contains("braquial") {
            return .brachialis
        }
        if text.contains("biceps") {
            return .biceps
        }
        if text.contains("triceps") {
            return .triceps
        }
        if text.contains("antebrazo") || text.contains("braquiorradial") {
            return .forearms
        }
        if text.contains("abdominal") || text.contains("core") {
            return .abs
        }
        if text.contains("cardio") {
            return .cardio
        }

        return nil
    }

    static func muscleList(from raw: String) -> [MuscleGroup] {
        var result: [MuscleGroup] = []

        for token in raw.components(separatedBy: ",") {
            let normalized: String = normalizedName(token)
            guard !normalized.isEmpty else { continue }
            // Braquiorradial y ancóneo no existen en la app: se ignoran al leer el catálogo.
            guard !ignoredCatalogMuscleTokens.contains(where: { (ignored: String) -> Bool in
                return normalized.contains(ignored)
            }) else { continue }

            // El catálogo nombra explícitamente las dos zonas. Se conservan
            // ambas en lugar de descartar «media» al elegir un solo grupo.
            if normalized.contains("espalda"), normalized.contains("dorsal"), normalized.contains("media") {
                for group in [MuscleGroup.lats, MuscleGroup.upperBack] where !result.contains(group) {
                    result.append(group)
                }
                continue
            }

            guard let group: MuscleGroup = muscle(for: token) else { continue }
            guard !result.contains(group) else { continue }
            result.append(group)
        }

        return result
    }

    /// Devuelve los nombres originales de los músculos que no tienen
    /// equivalencia exacta en `MuscleGroup`, sin modificarlos ni eliminarlos.
    static func unmappedMuscles(in raw: String) -> [String] {
        var result: [String] = []

        for token in raw.components(separatedBy: ",") {
            let trimmed: String = token.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            guard muscle(for: trimmed) == nil else { continue }
            guard !result.contains(trimmed) else { continue }
            result.append(trimmed)
        }

        return result
    }

    static func primaryMuscles(for record: CatalogExerciseRecord) -> [MuscleGroup] {
        return catalogMuscles(primaryRaw: record.primaryRaw, secondaryRaw: record.secondaryRaw).primary
    }

    static func secondaryMuscles(for record: CatalogExerciseRecord) -> [MuscleGroup] {
        return catalogMuscles(primaryRaw: record.primaryRaw, secondaryRaw: record.secondaryRaw).secondary
    }

    /// Músculos del catálogo que la app no modela. Se ignoran al leer el
    /// catálogo, sin crear un grupo nuevo ni un secundario de antebrazo.
    static let ignoredCatalogMuscleTokens: [String] = ["braquiorradial", "anconeo"]

    /// `true` si el catálogo nombra el braquial como principal o secundario.
    static func mentionsBrachialis(primaryRaw: String, secondaryRaw: String) -> Bool {
        return muscleList(from: primaryRaw).contains(.brachialis)
            || muscleList(from: secondaryRaw).contains(.brachialis)
    }

    /// Clasificación muscular de un ejercicio del catálogo a partir de sus dos
    /// textos originales. Fuente única para el catálogo, la referencia de
    /// procedencia y la migración del braquial.
    ///
    /// Regla del braquial (decisión del propietario, 17-12-2026):
    /// - Si el catálogo lo nombra como principal (curl martillo), el principal
    ///   es el braquial junto al bíceps y el grupo objetivo es el braquial.
    /// - Si lo nombra como secundario (curl bayesiano, predicador, barra EZ), el
    ///   bíceps sigue como principal y el braquial pasa a secundario.
    static func catalogMuscles(
        primaryRaw: String,
        secondaryRaw: String
    ) -> (primary: [MuscleGroup], secondary: [MuscleGroup]) {
        let primaryList: [MuscleGroup] = muscleList(from: primaryRaw)
        let secondaryList: [MuscleGroup] = muscleList(from: secondaryRaw)

        guard mentionsBrachialis(primaryRaw: primaryRaw, secondaryRaw: secondaryRaw) else {
            let primary: [MuscleGroup] = MuscleGroup.normalizedPrimaryList(primaryList)
            return (
                primary: primary,
                secondary: MuscleGroup.normalizedSecondaryList(secondaryList, excluding: primary)
            )
        }

        if primaryList.contains(.brachialis) {
            var promoted: [MuscleGroup] = [.brachialis]
            if primaryList.contains(.biceps) || secondaryList.contains(.biceps) {
                promoted.append(.biceps)
            }
            for group in primaryList where group != .brachialis && group != .biceps {
                promoted.append(group)
            }
            let primary: [MuscleGroup] = MuscleGroup.normalizedPrimaryList(promoted)
            let remaining: [MuscleGroup] = secondaryList.filter { (group: MuscleGroup) -> Bool in
                return group != .brachialis && group != .biceps
            }
            return (
                primary: primary,
                secondary: MuscleGroup.normalizedSecondaryList(remaining, excluding: primary)
            )
        }

        // El braquial solo es secundario: el principal del catálogo no cambia.
        let primary: [MuscleGroup] = MuscleGroup.normalizedPrimaryList(primaryList)
        let withBrachialis: [MuscleGroup] = [.brachialis] + secondaryList.filter { (group: MuscleGroup) -> Bool in
            return group != .brachialis
        }
        return (
            primary: primary,
            secondary: MuscleGroup.normalizedSecondaryList(withBrachialis, excluding: primary)
        )
    }
}
