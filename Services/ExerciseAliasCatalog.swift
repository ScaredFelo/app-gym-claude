import Foundation

// MARK: - Equivalencias de nombres de ejercicio

/// Tabla de equivalencias entre nombres de ejercicio del catálogo: cada nombre
/// canónico en castellano con sus alias (variantes en castellano y nombres en
/// inglés habituales).
///
/// La usan el sembrado del catálogo (`MockDataGenerator`) y la resolución de
/// ejercicios del generador de rutinas (`RoutineService`). Antes vivía dentro
/// de `ExerciseDuplicateService`; al retirarse ese servicio se ha movido aquí
/// sin cambiar ni una entrada de la tabla ni la regla de normalización.
///
/// Solo agrupa nombres que estén en la tabla o que coincidan al normalizar
/// (mayúsculas, acentos y espacios). No hay traducciones automáticas ni
/// comparaciones por palabras sueltas.
enum ExerciseAliasCatalog {

    // MARK: Clave canónica

    /// Clave del movimiento: el nombre canónico del catálogo cuando el nombre
    /// aparece en la tabla explícita y, si no, el propio nombre normalizado.
    /// Dos nombres distintos nunca comparten clave por traducción.
    static func canonicalKey(for name: String) -> String {
        let normalizedName: String = normalize(name)
        if let renamedTo: String = renamedIndex[normalizedName] {
            // Nombre antiguo de la simplificación de duplicados: se resuelve al definitivo.
            let target: String = normalize(renamedTo)
            return aliasIndex[target] ?? target
        }
        return aliasIndex[normalizedName] ?? normalizedName
    }

    /// Nombre definitivo de un ejercicio al que se le ha dado un nombre antiguo
    /// en la simplificación de duplicados. Clave: nombre antiguo normalizado.
    /// Mantiene la identidad por nombre en sembrado, importación y copias.
    static func definitiveName(forLegacyName name: String) -> String? {
        return renamedIndex[normalize(name)]
    }

    /// Nombres antiguos → definitivos (SIMPLIFICACION_DUPLICADOS_diseno.md).
    private static let legacyRenames: [String: String] = [
        "Remo libre": "Remo libre con barra",
        "Jalón al pecho agarre ancho prono": "Jalón al pecho",
        "Jalon al pecho": "Jalón al pecho",
        "Jalón al pecho agarre neutro": "Jalón al pecho",
        "Jalón a la cara": "Face pull en polea alta",
        "Seated cable fly": "Cruces de polea sentado",
        "Aperturas en máquina": "Aperturas en máquina contractora (Peck deck)",
        "Press de hombros en maquina": "Press de hombro en máquina",
        "Elevaciones laterales mancuerna": "Elevaciones laterales con mancuernas",
        "Elevación de talones de pie en máquina": "Elevacion de talones de pie",
        "Elevación de talones sentado en máquina": "Elevacion talones sentado",
        "Extensión de cuádriceps en máquina": "Extension de quadriceps",
        "Sentadilla búlgara con mancuernas": "Bulgaras",
        "Abducción de cadera en máquina": "Abduccion en maquina",
        "Aductores en máquina": "Aduccion de cadera en maquina",
        "Peso muerto rumano con barra": "Peso muerto rumano (RDL)",
        "Curl femoral sentado": "Flexion de pierna sentado",
        "Curl femoral tumbado": "Flexion de pierna estirado",
        "Isolateral reverse fly en máquina": "Aperturas inversas en maquina",
        "Extensión de tríceps por encima de la cabeza en polea": "Extensión de tríceps sobre la cabeza",
        "Press francés con mancuernas en banco plano": "Press frances",
        "Curl de bíceps en banco Scott en máquina": "Curl predicador",
        "Curl de bíceps con barra Z": "Curl con barra EZ",
        "Press banca inclinado en multipower": "Press banca inclinado",
        "Extensión de tríceps en polea": "Pushdowns",
        "Extensión de tríceps en polea con barra": "Pushdowns",
        "Extensión de tríceps en polea con cuerda": "Pushdowns",
        "Pullover en polea alta con cuerda": "Pullover en polea alta",
        "Fondos en paralelas lastrados": "Fondos en paralelas",
    ]

    /// Índice normalizado de `legacyRenames`. Se construye sin usar literales
    /// de diccionario con claves repetidas (no fallaría al compilar).
    private static let renamedIndex: [String: String] = {
        var index: [String: String] = [:]
        for (old, new) in legacyRenames {
            index[normalizeForIndex(old)] = new
        }
        return index
    }()

    private static func normalizeForIndex(_ text: String) -> String {
        return normalize(text)
    }

    // MARK: Normalización

    private static func normalize(_ text: String) -> String {
        let folded: String = ExerciseRules.comparisonKey(text)
        let collapsed: String = folded
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { (part: String) -> Bool in return !part.isEmpty }
            .joined(separator: " ")
        return collapsed
    }

    // MARK: Tabla de nombres canónicos

    /// Nombre en castellano de cada ejercicio del catálogo con sus alias
    /// (variantes en castellano y nombres en inglés habituales). Es la única
    /// fuente de equivalencias: lo que no esté aquí sólo casa consigo mismo.
    private static let canonicalGroups: [String: [String]] = [
        "Press banca plano": [
            "press banca", "press de banca", "press plano", "bench press",
            "flat bench press", "barbell bench press", "press banca con barra"
        ],
        "Press banca inclinado": [
            "press inclinado", "incline press", "incline bench press", "incline bench",
            "press banca superior", "press inclinado con barra"
        ],
        "Press declinado": [
            "press banca declinado", "decline press", "decline bench press"
        ],
        "Fondos en paralelas": [
            "fondos", "dips", "chest dips", "fondos en paralela", "parallel dips", "fondos en barra"
        ],
        "Aperturas con mancuernas": [
            "aperturas con mancuerna", "dumbbell fly", "dumbbell flyes", "aperturas planas",
            "fly con mancuernas", "aperturas"
        ],
        "Aperturas en máquina": [
            "pec deck", "pec-deck", "contractor", "mariposa", "butterfly",
            "aperturas en maquina", "machine fly"
        ],
        "Cruces de polea sentado": [
            "cruces de polea", "seated cable fly", "cable fly sentado", "crossover",
            "aperturas en polea sentado", "cable crossover"
        ],
        "Dominadas": [
            "dominada", "pull up", "pull-up", "pullup", "chin up", "chin-up",
            "tracciones en barra", "dominadas pronas"
        ],
        "Jalon al pecho": [
            "jalon al pecho", "jalon pecho", "lat pulldown", "pulldown", "jalon al frente"
        ],
        "Remo libre": [
            "remo con barra", "barbell row", "remo barra", "bent over row",
            "remo inclinado con barra"
        ],
        "Remo T-bar": [
            "remo t bar", "t-bar row", "t bar row", "remo en t"
        ],
        "Pullover en polea alta": [
            "pullover", "pullover en polea", "cable pullover", "pull over"
        ],
        "Remo en maquina": [
            "remo maquina", "remo sentado", "seated row", "machine row",
            "remo con pecho apoyado", "remo apoyado"
        ],
        "Remo Pendlay": [
            "pendlay row", "remo pendlay", "pendlay"
        ],
        "Remo al menton": [
            "remo al menton", "upright row"
        ],
        "Encogimientos con barra": [
            "encogimientos", "shrug", "barbell shrug", "encogimiento de hombros", "shrugs"
        ],
        "Peso muerto convencional": [
            "peso muerto", "deadlift", "conventional deadlift", "peso muerto clasico"
        ],
        "Hiperextensiones": [
            "hiperextension", "hyperextension", "back extension", "extension lumbar",
            "banco romano", "extension de espalda"
        ],
        "Press militar": [
            "press de hombros", "press hombro", "shoulder press", "overhead press",
            "military press", "press de hombro"
        ],
        "Press Arnold": [
            "arnold press", "press arnold"
        ],
        "Press de hombros en maquina": [
            "press hombros en maquina", "machine shoulder press",
            "press en maquina de hombros", "press militar en maquina"
        ],
        "Elevaciones laterales mancuerna": [
            "elevaciones laterales", "elevacion lateral", "elevaciones laterales con mancuernas",
            "lateral raise", "lateral raises", "vuelos laterales",
            "elevaciones laterales con mancuerna"
        ],
        "Elevaciones laterales en polea": [
            "elevacion lateral en polea", "elevaciones laterales polea", "cable lateral raise",
            "lateral raise cable"
        ],
        "Elevaciones laterales en máquina": [
            "elevaciones laterales maquina", "elevacion lateral en maquina",
            "machine lateral raise", "lateral raise machine"
        ],
        "Elevaciones frontales": [
            "elevacion frontal", "front raise", "front raises", "elevaciones frontales con mancuernas"
        ],
        "Jalón a la cara": [
            "jalon a la cara", "face pull", "face pulls", "tiron a la cara", "face pull en polea"
        ],
        "Pajaros con mancuernas": [
            "pajaros", "reverse fly", "rear delt fly", "aperturas inversas con mancuernas",
            "dumbbell reverse fly", "pajaros con mancuerna"
        ],
        "Aperturas inversas en maquina": [
            "aperturas inversas", "aperturas inversas maquina", "reverse pec deck",
            "rear delt machine", "machine reverse fly"
        ],
        "Aperturas inversas en polea": [
            "isololateral reverse fly", "aperturas inversas polea", "reverse fly en polea",
            "cable reverse fly", "reverse fly polea"
        ],
        "Curl en mancuerna": [
            "curl con mancuernas", "curl con mancuerna", "curl mancuerna", "dumbbell curl",
            "curl biceps con mancuernas", "curl alterno con mancuernas"
        ],
        "Curl con barra EZ": [
            "curl con barra", "curl ez", "ez bar curl", "barbell curl",
            "curl de biceps con barra", "curl barra"
        ],
        "Curl predicador": [
            "preacher curl", "curl scott", "curl en banco scott"
        ],
        "Curl en polea": [
            "curl polea", "cable curl", "curl en polea baja", "curl biceps en polea"
        ],
        "Curl araña": [
            "spider curl", "curl arana", "curl en banco inclinado prono"
        ],
        "Extensión de tríceps en polea": [
            "triceps pushdowns", "triceps pushdown", "pushdown", "extension de triceps",
            "extension de triceps en polea", "triceps en polea", "cable pushdown",
            "extension triceps polea"
        ],
        "Press cerrado": [
            "close grip bench press", "close grip press", "press banca cerrado",
            "press de banca cerrado", "press cerrado al pecho"
        ],
        "Press frances": [
            "press frances", "skull crusher", "skullcrusher", "press frances con barra",
            "extension de triceps tumbado"
        ],
        "Extensión de tríceps sobre la cabeza": [
            "extension tras nuca", "extension sobre la cabeza", "overhead extension",
            "overhead triceps extension", "triceps sobre cabeza",
            "extension tras nuca con mancuerna", "extension de triceps sobre la cabeza",
            "extension de triceps por encima de la cabeza", "extension de triceps sobre cabeza"
        ],
        "Curl de muneca": [
            "curl de muneca", "wrist curl", "curl muneca", "curl de munecas"
        ],
        "Curl invertido": [
            "reverse curl", "curl inverso", "curl con barra invertido"
        ],
        "Crunch en polea": [
            "crunch polea", "cable crunch", "abdominales en polea", "crunch con polea"
        ],
        "Elevacion de piernas colgado": [
            "elevacion de piernas", "hanging leg raise", "leg raise",
            "elevacion de piernas en barra", "elevaciones de piernas colgado"
        ],
        "Sentadilla libre": [
            "sentadilla", "squat", "back squat", "barbell squat",
            "sentadilla con barra", "sentadilla trasera"
        ],
        "Bulgaras": [
            "bulgaras", "bulgara", "split squat", "sentadilla bulgara",
            "bulgarian split squat", "zancada bulgara"
        ],
        "Prensa de piernas": [
            "prensa", "leg press", "prensa 45", "prensa inclinada"
        ],
        "Sentadilla en máquina": [
            "sentadilla hack", "hack squat", "hack", "sentadilla hack machine",
            "sentadilla maquina", "sentadilla guiada", "sentadilla en multipower"
        ],
        "Zancadas": [
            "zancada", "lunge", "lunges", "zancadas con mancuernas"
        ],
        "Extension de quadriceps": [
            "extension de quadriceps", "leg extension", "extension de piernas",
            "extension de cuadriceps en maquina"
        ],
        "Peso muerto rumano (RDL)": [
            "peso muerto rumano", "rdl", "romanian deadlift", "stiff leg deadlift",
            "peso muerto piernas rigidas"
        ],
        "Flexion de pierna estirado": [
            "curl femoral tumbado", "leg curl tumbado", "lying leg curl",
            "curl femoral estirado", "femoral tumbado"
        ],
        "Flexion de pierna sentado": [
            "curl femoral sentado", "seated leg curl", "femoral sentado", "leg curl sentado"
        ],
        "Hip thrust con barra": [
            "hip thrust", "empuje de cadera", "barbell hip thrust", "puente de gluteo con barra"
        ],
        "Patada de gluteo en polea": [
            "patada de gluteo", "glute kickback", "patada gluteo polea", "kickback de gluteo"
        ],
        "Abduccion en maquina": [
            "abduccion de cadera", "abductor en maquina", "hip abduction",
            "abduccion cadera maquina", "abductores"
        ],
        "Aduccion de cadera en maquina": [
            "aduccion de cadera", "hip adduction", "aductores en maquina", "aduccion en maquina"
        ],
        "Elevacion talones sentado": [
            "elevacion de talones sentado", "gemelos sentado", "seated calf raise",
            "elevacion de gemelos sentado"
        ],
        "Elevacion de talones de pie": [
            "elevacion de talones", "gemelos de pie", "standing calf raise",
            "elevacion de gemelos", "calf raise"
        ],
        // Cardio: los alias son nombres completos de máquina, nunca "remo"
        // suelto, para no fundir el ergómetro con los remos de espalda.
        "Bicicleta estática": [
            "bicicleta", "bici", "bici estatica", "bicicleta fija", "spinning",
            "exercise bike", "static bike", "bicicleta de spinning"
        ],
        "Cinta de correr": [
            "cinta", "treadmill", "cinta de caminar", "correr en cinta", "cinta andadora"
        ],
        "Subir escaleras": [
            "escaleras", "escalador", "maquina de escaleras", "stairmaster",
            "stair master", "stepmill", "stair climber"
        ],
        "Máquina de remar": [
            "maquina de remo", "remo ergometro", "ergometro", "remo indoor",
            "rowing machine", "rower"
        ],
        // Core isométrico: "plancha" a secas es la frontal, la lateral se
        // resuelve por su propio nombre.
        "Plancha frontal": [
            "plancha", "plancha abdominal", "plancha isometrica", "front plank", "plank"
        ],
        "Plancha lateral": [
            "planchas laterales", "side plank"
        ],
        "Hollow hold": [
            "hollow", "hollow body", "hollow body hold"
        ],
        "Dead bug": [
            "deadbug", "dead-bug", "bicho muerto"
        ],
        "Bird dog": [
            "birddog", "perro pajaro"
        ]
    ]

    /// Índice nombre normalizado → nombre canónico en castellano.
    private static let aliasIndex: [String: String] = {
        var index: [String: String] = [:]

        for canonical in canonicalGroups.keys.sorted() {
            index[normalize(canonical)] = canonical
        }

        for canonical in canonicalGroups.keys.sorted() {
            for alias in canonicalGroups[canonical] ?? [] {
                let key: String = normalize(alias)
                if index[key] == nil {
                    index[key] = canonical
                }
            }
        }

        // Los nombres canónicos siempre mandan sobre cualquier alias.
        for canonical in canonicalGroups.keys.sorted() {
            index[normalize(canonical)] = canonical
        }

        return index
    }()
}
