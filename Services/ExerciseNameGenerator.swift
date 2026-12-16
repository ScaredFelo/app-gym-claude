import Foundation

// MARK: - Generador de nombre de ejercicio

/// Patrón de movimiento elegido en EJE.03. Lista confirmada por el propietario
/// (16-12-2026). Es un valor de presentación: no se guarda como clave.
enum ExercisePattern: String, CaseIterable, Identifiable {
    case press
    case jalon
    case remo
    case curl
    case sentadilla
    case bisagra
    case zancada
    case aislamiento
    case transporte

    var id: String { rawValue }

    /// Texto que aparece en el nombre generado.
    var label: String {
        switch self {
        case .press: return "Press"
        case .jalon: return "Jalón"
        case .remo: return "Remo"
        case .curl: return "Curl"
        case .sentadilla: return "Sentadilla"
        case .bisagra: return "Bisagra"
        case .zancada: return "Zancada"
        case .aislamiento: return "Aislamiento"
        case .transporte: return "Transporte"
        }
    }
}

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
    var pattern: ExercisePattern?
    var grip: ExerciseGrip?
    var gripWidth: ExerciseGripWidth?
    /// Nombre del equipamiento tal como se muestra en la app (p. ej. «Poleas»).
    var equipmentLabel: String?

    init(
        pattern: ExercisePattern? = nil,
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
/// Reglas (propuesta pendiente de validar con ejemplos reales):
/// - Base: el patrón (p. ej. «Jalón»). Sin patrón no hay nombre sugerido.
/// - El agarre se añade solo si está definido: «agarre ancho prono».
///   Si hay ancho sin agarre, se ignora el ancho.
/// - El equipamiento va entre paréntesis si se conoce.
///
/// Ejemplo: patrón jalón, agarre neutro, poleas → «Jalón agarre neutro (Poleas)».
enum ExerciseNameGenerator {

    /// Nombre sugerido, o `nil` si todavía no hay patrón elegido.
    static func suggestedName(for options: ExerciseNameOptions) -> String? {
        guard let pattern = options.pattern else { return nil }

        var name: String = pattern.label

        if let grip = options.grip {
            name += " agarre"
            if let width = options.gripWidth {
                name += " \(width.label)"
            }
            name += " \(grip.label)"
        }

        if let equipment = options.equipmentLabel?.trimmingCharacters(in: .whitespacesAndNewlines),
           !equipment.isEmpty {
            name += " (\(equipment))"
        }

        return name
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
