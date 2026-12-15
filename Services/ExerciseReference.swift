import Foundation

// MARK: - Procedencia de un dato

/// De dónde sale una característica de la referencia.
///
/// - `declared`: la fuente la declara de forma explícita.
/// - `inferred`: la app la deduce (por ejemplo, equipamiento a partir del nombre).
/// - `unknown`: no hay dato.
///
/// Una característica inferida nunca puede producir una coincidencia definitiva
/// ni un conflicto declarado.
enum ReferenceProvenance: String, Equatable {
    case declared
    case inferred
    case unknown
}

/// Valor de una característica con su procedencia.
///
/// No convierte un valor ausente en un valor por defecto: `unknown` no es
/// «bilateral», ni «peso libre», ni «sin accesorio».
enum ReferenceValue<Value: Equatable>: Equatable {
    case declared(Value)
    case inferred(Value)
    case unknown

    var value: Value? {
        switch self {
        case .declared(let value), .inferred(let value):
            return value
        case .unknown:
            return nil
        }
    }

    var provenance: ReferenceProvenance {
        switch self {
        case .declared:
            return .declared
        case .inferred:
            return .inferred
        case .unknown:
            return .unknown
        }
    }

    var isDeclared: Bool {
        if case .declared = self { return true }
        return false
    }

    var isKnown: Bool {
        return value != nil
    }
}

// MARK: - Ejes de variante

enum ReferenceExerciseType: String, Equatable {
    case compound
    case isolation
}

enum ReferenceGrip: String, Equatable {
    case pronated
    case supinated
    case neutral
    case mixed
}

enum ReferenceGripWidth: String, Equatable {
    case wide
    case medium
    case close
}

enum ReferenceAttachment: String, Equatable {
    case bar
    case rope
    case handle
    case none
}

enum ReferenceLaterality: String, Equatable {
    case bilateral
    case unilateral
}

enum ReferenceLoadingUnit: String, Equatable {
    case repetitions
    case seconds
    case minutes
}

enum ReferenceMovementPattern: String, Equatable {
    case horizontalPush
    case verticalPush
    case horizontalPull
    case verticalPull
    case squat
    case hinge
    case lunge
    case isolation
    case carry
}

// MARK: - Firma de variante

/// Características que distinguen variantes legítimas de un mismo movimiento.
///
/// No es una identidad. Dos firmas iguales no demuestran que dos ejercicios
/// sean la misma fila: solo indican que no se ha encontrado una contradicción.
///
/// Solo contiene ejes que el resolutor compara y que alguna fuente del proyecto
/// puede rellenar. Un eje sin productor ni lectura sería código muerto.
struct VariantSignature: Equatable {
    var movementFamily: ReferenceValue<String> = .unknown
    var movementPattern: ReferenceValue<ReferenceMovementPattern> = .unknown
    var exerciseType: ReferenceValue<ReferenceExerciseType> = .unknown
    var equipment: ReferenceValue<EquipmentType> = .unknown
    var grip: ReferenceValue<ReferenceGrip> = .unknown
    var gripWidth: ReferenceValue<ReferenceGripWidth> = .unknown
    var attachment: ReferenceValue<ReferenceAttachment> = .unknown
    var laterality: ReferenceValue<ReferenceLaterality> = .unknown
    var loadingUnit: ReferenceValue<ReferenceLoadingUnit> = .unknown

    init(
        movementFamily: ReferenceValue<String> = .unknown,
        movementPattern: ReferenceValue<ReferenceMovementPattern> = .unknown,
        exerciseType: ReferenceValue<ReferenceExerciseType> = .unknown,
        equipment: ReferenceValue<EquipmentType> = .unknown,
        grip: ReferenceValue<ReferenceGrip> = .unknown,
        gripWidth: ReferenceValue<ReferenceGripWidth> = .unknown,
        attachment: ReferenceValue<ReferenceAttachment> = .unknown,
        laterality: ReferenceValue<ReferenceLaterality> = .unknown,
        loadingUnit: ReferenceValue<ReferenceLoadingUnit> = .unknown
    ) {
        self.movementFamily = movementFamily
        self.movementPattern = movementPattern
        self.exerciseType = exerciseType
        self.equipment = equipment
        self.grip = grip
        self.gripWidth = gripWidth
        self.attachment = attachment
        self.laterality = laterality
        self.loadingUnit = loadingUnit
    }
}

// MARK: - Referencia

/// Origen de una definición de referencia.
enum ReferenceSource: String, Equatable {
    case exerciseCatalogJSON
    case mockSeed
    case importedFile
    case manual
}

/// Definición de un ejercicio procedente de una fuente de referencia.
///
/// No es una fila de SwiftData. `uuid` es opcional a propósito: el catálogo
/// actual no tiene identificadores y no se le inventa ninguno. `referenceKey`
/// es una clave semántica estable, no una identidad persistida.
struct ExerciseReference: Equatable {
    let uuid: UUID?
    /// Clave de familia o de referencia. Nunca sustituye al UUID.
    let referenceKey: String?
    let name: String
    let aliases: [String]
    let primaryMuscle: MuscleGroup?
    let secondaryMuscles: [MuscleGroup]
    let signature: VariantSignature
    let source: ReferenceSource

    init(
        uuid: UUID? = nil,
        referenceKey: String? = nil,
        name: String,
        aliases: [String] = [],
        primaryMuscle: MuscleGroup? = nil,
        secondaryMuscles: [MuscleGroup] = [],
        signature: VariantSignature = VariantSignature(),
        source: ReferenceSource = .manual
    ) {
        self.uuid = uuid
        self.referenceKey = referenceKey
        self.name = name
        self.aliases = aliases
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.signature = signature
        self.source = source
    }
}

/// Vista ligera de un ejercicio persistido, preparada por quien llama.
///
/// Contiene solo lo necesario para comparar. No expone `Exercise`, ni el
/// contexto, ni relaciones de SwiftData.
struct CandidateExercise: Equatable {
    let id: UUID
    let name: String
    let aliases: [String]
    let referenceKey: String?
    let primaryMuscle: MuscleGroup?
    let secondaryMuscles: [MuscleGroup]
    let signature: VariantSignature

    init(
        id: UUID,
        name: String,
        aliases: [String] = [],
        referenceKey: String? = nil,
        primaryMuscle: MuscleGroup? = nil,
        secondaryMuscles: [MuscleGroup] = [],
        signature: VariantSignature = VariantSignature()
    ) {
        self.id = id
        self.name = name
        self.aliases = aliases
        self.referenceKey = referenceKey
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
        self.signature = signature
    }
}
