import Foundation

// MARK: - Generador de nombre de ejercicio

/// Agarre elegido en EJE.03. Solo tiene sentido en algunos patrones.
enum ExerciseGrip: String, CaseIterable, Identifiable {
    case prono
    case supino
    case neutro
    case mixto

    var id: String { rawValue }

    var label: String {
        switch self {
        case .prono: return "prono"
        case .supino: return "supino"
        case .neutro: return "neutro"
        case .mixto: return "mixto"
        }
    }
}

/// Ancho del agarre. Solo se elige si hay agarre.
enum ExerciseGripWidth: String, CaseIterable, Identifiable {
    case ancho
    case medio
    case cerrado

    var id: String { rawValue }

    var label: String {
        switch self {
        case .ancho: return "ancho"
        case .medio: return "medio"
        case .cerrado: return "cerrado"
        }
    }
}

/// Opciones que el usuario elige antes de que la app proponga el nombre.
struct ExerciseNameOptions: Equatable {
    var pattern: ExerciseFamily?
    var grip: ExerciseGrip?
    var gripWidth: ExerciseGripWidth?
    /// Nombre del equipamiento tal como se muestra en la app (p. ej. «Poleas»).
    var equipmentLabel: String?

    init(
        pattern: ExerciseFamily? = nil,
        grip: ExerciseGrip? = nil,
        gripWidth: ExerciseGripWidth? = nil,
        equipmentLabel: String? = nil
    ) {
        self.pattern = pattern
        self.grip = grip
        self.gripWidth = gripWidth
        self.equipmentLabel = equipmentLabel
    }
}

/// Genera el nombre sugerido y la clave con la que se detectan repetidos.
///
/// Reglas:
/// - Base: la familia de movimiento (p. ej. «Press inclinado»). Sin familia no
///   hay nombre sugerido.
/// - Agarre, si está definido: «agarre neutro» o «agarre ancho prono».
///   El ancho solo se añade si hay agarre.
/// - Equipamiento, si se ha elegido: «con mancuernas», «con poleas».
///
/// Ejemplos: «Press inclinado con mancuernas»,
/// «Tracción vertical agarre neutro con poleas».
/// Un nombre que el usuario escriba a mano nunca se sobrescribe: eso lo decide
/// la pantalla, no este generador.
enum ExerciseNameGenerator {

    /// Nombre sugerido, o `nil` si no hay ni familia ni agarre elegidos.
    /// El agarre siempre aparece en el nombre cuando está elegido, con o sin familia.
    static func suggestedName(for options: ExerciseNameOptions) -> String? {
        var name: String = options.pattern?.label ?? ""

        if let grip = options.grip {
            name += name.isEmpty ? "Agarre" : " agarre"
            if let width = options.gripWidth {
                name += " \(width.label)"
            }
            name += " \(grip.label)"
        }

        // El equipamiento solo no describe un ejercicio: sin familia ni agarre no hay nombre.
        if !name.isEmpty,
           let equipment = options.equipmentLabel?.trimmingCharacters(in: .whitespacesAndNewlines),
           !equipment.isEmpty {
            name += " con \(equipment.lowercased())"
        }

        return name.isEmpty ? nil : name
    }

    /// Clave de comparación para detectar repetidos: minúsculas, sin acentos y
    /// con espacios normalizados. Usa la misma regla que el resto de la app.
    static func duplicateKey(for name: String) -> String {
        ExerciseRules.normalizedName(name)
    }

    /// `true` si el nombre coincide con alguno de los existentes, sin distinguir
    /// mayúsculas, acentos ni espacios repetidos.
    static func isDuplicate(_ name: String, amongExisting existing: [String]) -> Bool {
        let key: String = duplicateKey(for: name)
        guard !key.isEmpty else { return false }
        return existing.contains { duplicateKey(for: $0) == key }
    }
}
