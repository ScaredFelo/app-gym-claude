import Foundation

// MARK: - Asignación de familias del catálogo

/// Familia de movimiento y agarre de cada ejercicio del catálogo de la app,
/// según el apartado 16 del comparador (COMPARADOR_VISION_v17, lista de
/// familias v5). Lo usa `ExerciseFamilyBackfill` para rellenar solo los
/// ejercicios que aún no tienen opciones guardadas.
///
/// El agarre es el más habitual en cada ejercicio (p. ej. curl de bíceps supino,
/// dominadas prono); sin agarre solo en máquinas con agarre fijo y en piernas
/// sin agarre relevante. Los casos dudosos se revisan en ASIGNACIONES.md.
/// El equipamiento NO está en esta tabla: no se cambia aquí.
enum ExerciseFamilyAssignments {

    struct Assignment: Equatable {
        let family: ExerciseFamily
        let grip: ExerciseGrip?
        let gripWidth: ExerciseGripWidth?
    }

    /// Tabla de origen: nombre, familia (ID v5), agarre y ancho.
    private static let source: [(name: String, familyID: String, grip: ExerciseGrip?, width: ExerciseGripWidth?)] = [
        ("Press banca plano", "PUSH_01", .prono, .medio),
        ("Press plano con mancuernas", "PUSH_01", .prono, .medio),
        ("Press plano en máquina convergente", "PUSH_01", .prono, .medio),
        ("Press cerrado", "PUSH_01", .prono, .cerrado),
        ("Press banca inclinado", "PUSH_02", .prono, nil),
        ("Press banca inclinado con mancuernas", "PUSH_02", .prono, nil),
        ("Press banca inclinado en multipower", "PUSH_02", .prono, nil),
        ("Press declinado", "PUSH_03", .prono, nil),
        ("Press militar", "PUSH_04", .prono, .medio),
        ("Press Arnold", "PUSH_04", .mixto, nil),
        ("Press de hombros en maquina", "PUSH_04", nil, .medio),
        ("Press de hombro en máquina", "PUSH_04", nil, .medio),
        ("Aperturas con mancuernas", "PUSH_05", .neutro, nil),
        ("Aperturas en máquina", "PUSH_05", nil, nil),
        ("Aperturas en máquina contractora (Peck deck)", "PUSH_05", nil, nil),
        ("Cruces de polea sentado", "PUSH_05", .neutro, nil),
        ("Seated cable fly", "PUSH_05", .neutro, nil),
        ("Extensión de tríceps en polea", "PUSH_09", .prono, nil),
        ("Extensión de tríceps en polea con barra", "PUSH_09", .prono, nil),
        ("Extensión de tríceps en polea con cuerda", "PUSH_09", .neutro, nil),
        ("Press frances", "PUSH_10", .supino, nil),
        ("Press francés con mancuernas en banco plano", "PUSH_10", .neutro, nil),
        ("Extensión de tríceps sobre la cabeza", "PUSH_10", .neutro, nil),
        ("Extensión de tríceps por encima de la cabeza en polea", "PUSH_10", .neutro, nil),
        ("Fondos en paralelas", "PUSH_11", .neutro, nil),
        ("Fondos en paralelas lastrados", "PUSH_11", .neutro, nil),
        ("Remo libre", "PULL_01", .prono, nil),
        ("Remo libre con barra", "PULL_01", .prono, nil),
        ("Remo T-bar", "PULL_01", .neutro, nil),
        ("Remo Pendlay", "PULL_01", .prono, nil),
        ("Remo en polea baja (Gironda agarre cerrado)", "PULL_01", .neutro, .cerrado),
        ("Remo en maquina", "PULL_01", .neutro, nil),
        ("Remo con pecho apoyado en máquina", "PULL_01", .neutro, nil),
        ("Dominadas", "PULL_03", .prono, .ancho),
        ("Jalon al pecho", "PULL_03", .prono, .ancho),
        ("Jalón al pecho agarre ancho prono", "PULL_03", .prono, .ancho),
        ("Jalón al pecho agarre neutro", "PULL_03", .neutro, nil),
        ("Jalón unilateral en polea alta", "PULL_03", .neutro, nil),
        ("Pullover en polea alta", "PULL_05", .prono, nil),
        ("Pullover en polea alta con cuerda", "PULL_05", .neutro, nil),
        ("Encogimientos con barra", "PULL_06", .prono, nil),
        ("Encogimientos de trapecio en máquina", "PULL_06", .neutro, nil),
        ("Jalón a la cara", "PULL_07", .neutro, nil),
        ("Face pull en polea alta", "PULL_07", .neutro, nil),
        ("Curl bayesiano en polea", "PULL_08", .supino, nil),
        ("Curl inclinado con mancuernas (aún no está en el catálogo)", "PULL_08", .supino, nil),
        ("Curl en mancuerna", "PULL_09", .supino, nil),
        ("Curl martillo con mancuernas", "PULL_09", .neutro, nil),
        ("Curl martillo en polea con cuerda", "PULL_09", .neutro, nil),
        ("Curl en polea", "PULL_09", .supino, nil),
        ("Curl invertido", "PULL_09", .prono, nil),
        ("Curl con barra EZ", "PULL_09", .supino, nil),
        ("Curl de bíceps con barra Z", "PULL_09", .supino, nil),
        ("Curl araña", "PULL_11", .supino, nil),
        ("Curl predicador", "PULL_11", .supino, nil),
        ("Curl de bíceps en banco Scott en máquina", "PULL_11", .supino, nil),
        ("Sentadilla libre", "LEGS_01", .prono, nil),
        ("Sentadilla en máquina", "LEGS_01", nil, nil),
        ("Sentadilla hack en máquina", "LEGS_01", nil, nil),
        ("Sentadilla pendular en máquina", "LEGS_01", nil, nil),
        ("Prensa de piernas", "LEGS_03", nil, nil),
        ("Prensa de piernas inclinada", "LEGS_03", nil, nil),
        ("Prensa de piernas pies bajos", "LEGS_03", nil, nil),
        ("Zancadas", "LEGS_04", .neutro, nil),
        ("Bulgaras", "LEGS_04", .neutro, nil),
        ("Sentadilla búlgara con mancuernas", "LEGS_04", .neutro, nil),
        ("Extension de quadriceps", "LEGS_06", nil, nil),
        ("Extensión de cuádriceps en máquina", "LEGS_06", nil, nil),
        ("Flexion de pierna estirado", "LEGS_07", nil, nil),
        ("Flexion de pierna sentado", "LEGS_07", nil, nil),
        ("Curl femoral sentado", "LEGS_07", nil, nil),
        ("Curl femoral tumbado", "LEGS_07", nil, nil),
        ("Elevacion de talones de pie", "LEGS_09", nil, nil),
        ("Elevación de talones de pie en máquina", "LEGS_09", nil, nil),
        ("Elevación de talones en prensa", "LEGS_09", nil, nil),
        ("Elevacion talones sentado", "LEGS_10", nil, nil),
        ("Elevación de talones sentado en máquina", "LEGS_10", nil, nil),
        ("Peso muerto rumano (RDL)", "HIP_01", .prono, nil),
        ("Peso muerto rumano con barra", "HIP_01", .prono, nil),
        ("Peso muerto rumano con mancuernas", "HIP_01", .neutro, nil),
        ("Peso muerto rumano en multipower", "HIP_01", .prono, nil),
        ("Peso muerto convencional", "HIP_02", .prono, nil),
        ("Hip thrust con barra", "HIP_03", .prono, nil),
        ("Hip thrust en máquina", "HIP_03", nil, nil),
        ("Patada de gluteo en polea", "HIP_05", nil, nil),
        ("Abduccion en maquina", "HIP_06", nil, nil),
        ("Abducción de cadera en máquina", "HIP_06", nil, nil),
        ("Aduccion de cadera en maquina", "HIP_07", nil, nil),
        ("Aductores en máquina", "HIP_07", nil, nil),
        ("Hiperextensiones", "HIP_08", nil, nil),
        ("Elevaciones laterales mancuerna", "SHO_01", .neutro, nil),
        ("Elevaciones laterales con mancuernas", "SHO_01", .neutro, nil),
        ("Elevaciones laterales en máquina", "SHO_01", nil, nil),
        ("Elevaciones laterales en polea", "SHO_01", .neutro, nil),
        ("Elevaciones frontales", "SHO_02", .neutro, nil),
        ("Pajaros con mancuernas", "SHO_03", .neutro, nil),
        ("Aperturas inversas en maquina", "SHO_03", nil, nil),
        ("Aperturas inversas en polea", "SHO_03", .neutro, nil),
        ("Isolateral reverse fly en máquina", "SHO_03", nil, nil),
        ("Remo al menton", "SHO_06", .prono, nil),
        ("Curl de muneca", "FOR_01", .supino, nil),
        ("Crunch en polea", "CORE_01", .neutro, nil),
        ("Elevacion de piernas colgado", "CORE_03", .prono, nil),
        ("Bird dog", "CORE_05", nil, nil),
        ("Plancha frontal", "CORE_06", nil, nil),
        ("Plancha lateral", "CORE_06", nil, nil),
        ("Dead bug", "CORE_06", nil, nil),
        ("Hollow hold", "CORE_06", nil, nil),
    ]

    /// Búsqueda por nombre normalizado (sin acentos, mayúsculas ni espacios
    /// repetidos). Un nombre que no esté en la tabla devuelve `nil`.
    static func assignment(forName name: String) -> Assignment? {
        let key: String = ExerciseRules.normalizedName(name)
        return index[key]
    }

    private static let index: [String: Assignment] = {
        var result: [String: Assignment] = [:]
        for entry in source {
            guard let family = ExerciseFamily(rawValue: entry.familyID) else { continue }
            let key: String = ExerciseRules.normalizedName(entry.name)
            // Un mismo nombre aparece una sola vez; si se repitiera, gana el primero.
            if result[key] == nil {
                result[key] = Assignment(family: family, grip: entry.grip, gripWidth: entry.width)
            }
        }
        return result
    }()
}
