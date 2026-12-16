import Foundation

// MARK: - Familias de ejercicios

/// Familia de movimiento de un ejercicio (lista v5, cerrada por el propietario).
/// Cada ejercicio tiene una sola familia. El agarre y el material no cambian la familia.
/// El valor guardado es el identificador de la familia (p. ej. «PUSH_01»), que es estable.
enum ExerciseFamily: String, CaseIterable, Identifiable {
    case fpush01 = "PUSH_01"
    case fpush02 = "PUSH_02"
    case fpush03 = "PUSH_03"
    case fpush04 = "PUSH_04"
    case fpush05 = "PUSH_05"
    case fpush06 = "PUSH_06"
    case fpush09 = "PUSH_09"
    case fpush10 = "PUSH_10"
    case fpush11 = "PUSH_11"
    case fpull01 = "PULL_01"
    case fpull03 = "PULL_03"
    case fpull05 = "PULL_05"
    case fpull06 = "PULL_06"
    case fpull07 = "PULL_07"
    case fpull08 = "PULL_08"
    case fpull09 = "PULL_09"
    case fpull11 = "PULL_11"
    case fpull12 = "PULL_12"
    case flegs01 = "LEGS_01"
    case flegs03 = "LEGS_03"
    case flegs04 = "LEGS_04"
    case flegs05 = "LEGS_05"
    case flegs06 = "LEGS_06"
    case flegs07 = "LEGS_07"
    case flegs08 = "LEGS_08"
    case flegs09 = "LEGS_09"
    case flegs10 = "LEGS_10"
    case fhip01 = "HIP_01"
    case fhip02 = "HIP_02"
    case fhip03 = "HIP_03"
    case fhip04 = "HIP_04"
    case fhip05 = "HIP_05"
    case fhip06 = "HIP_06"
    case fhip07 = "HIP_07"
    case fhip08 = "HIP_08"
    case fsho01 = "SHO_01"
    case fsho02 = "SHO_02"
    case fsho03 = "SHO_03"
    case fsho04 = "SHO_04"
    case fsho05 = "SHO_05"
    case fsho06 = "SHO_06"
    case ffor01 = "FOR_01"
    case ffor02 = "FOR_02"
    case ffor03 = "FOR_03"
    case ffor04 = "FOR_04"
    case ffor05 = "FOR_05"
    case fcore01 = "CORE_01"
    case fcore02 = "CORE_02"
    case fcore03 = "CORE_03"
    case fcore04 = "CORE_04"
    case fcore05 = "CORE_05"
    case fcore06 = "CORE_06"
    case fcore07 = "CORE_07"

    var id: String { rawValue }

    /// Nombre de la familia tal como se muestra en la app.
    var label: String {
        switch self {
        case .fpush01: return "Press horizontal"
        case .fpush02: return "Press inclinado"
        case .fpush03: return "Press declinado"
        case .fpush04: return "Press vertical"
        case .fpush05: return "Aperturas horizontales"
        case .fpush06: return "Aperturas inclinadas"
        case .fpush09: return "Extensión de codo"
        case .fpush10: return "Extensión de codo sobre cabeza"
        case .fpush11: return "Fondos"
        case .fpull01: return "Remo horizontal (incluye con apoyo)"
        case .fpull03: return "Tracción vertical (incluye dominadas)"
        case .fpull05: return "Pullover"
        case .fpull06: return "Encogimientos"
        case .fpull07: return "Face pull"
        case .fpull08: return "Curl con brazo detrás del cuerpo"
        case .fpull09: return "Curl neutro (brazo paralelo al cuerpo)"
        case .fpull11: return "Curl con brazo delante (hombro flexionado)"
        case .fpull12: return "Retracción escapular"
        case .flegs01: return "Sentadilla (incluye guiadas)"
        case .flegs03: return "Prensa"
        case .flegs04: return "Unilateral de rodilla"
        case .flegs05: return "Subida a plataforma"
        case .flegs06: return "Extensión de rodilla"
        case .flegs07: return "Flexión de rodilla"
        case .flegs08: return "Flexión de rodilla con peso corporal"
        case .flegs09: return "Flexión plantar"
        case .flegs10: return "Flexión plantar con rodilla flexionada"
        case .fhip01: return "Bisagra de cadera"
        case .fhip02: return "Peso muerto convencional"
        case .fhip03: return "Extensión de cadera horizontal"
        case .fhip04: return "Extensión de cadera unilateral"
        case .fhip05: return "Extensión de cadera en polea"
        case .fhip06: return "Abducción de cadera"
        case .fhip07: return "Aducción de cadera"
        case .fhip08: return "Extensión lumbar"
        case .fsho01: return "Elevación lateral"
        case .fsho02: return "Elevación frontal"
        case .fsho03: return "Posterior de hombro"
        case .fsho04: return "Rotación externa"
        case .fsho05: return "Rotación interna"
        case .fsho06: return "Remo vertical (nueva)"
        case .ffor01: return "Flexión de muñeca"
        case .ffor02: return "Extensión de muñeca"
        case .ffor03: return "Pronación"
        case .ffor04: return "Supinación"
        case .ffor05: return "Agarre"
        case .fcore01: return "Flexión de tronco"
        case .fcore02: return "Retroversión pélvica"
        case .fcore03: return "Elevación de piernas"
        case .fcore04: return "Rotación de tronco"
        case .fcore05: return "Anti-rotación"
        case .fcore06: return "Anti-extensión"
        case .fcore07: return "Flexión lateral"
        }
    }
}

// MARK: - Qué configuración muestra cada familia

extension ExerciseFamily {
    /// El agarre importa solo en remos y tracciones verticales.
    var showsGrip: Bool {
        switch self {
        case .fpull01, .fpull03: return true
        default: return false
        }
    }

    /// El ancho importa en press y en remos/tracciones.
    var showsGripWidth: Bool {
        switch self {
        case .fpush01, .fpush04, .fpull01, .fpull03: return true
        default: return false
        }
    }
}
