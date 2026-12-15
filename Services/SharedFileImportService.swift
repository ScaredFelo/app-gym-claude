import Foundation
import UniformTypeIdentifiers

// MARK: - Errores

/// Motivos por los que un archivo `.json` elegido en Ajustes → Importar rutina
/// o split no se puede importar. Los errores de contenido de la rutina o del
/// split los siguen dando `RoutineImportError` y `SplitImportError`.
enum SharedFileImportError: LocalizedError, Equatable {
    case unsupportedFileType
    case unreadableFile
    case fileTooLarge
    case notAnAppGymFile
    case backupFile

    var errorDescription: String? {
        switch self {
        case .unsupportedFileType:
            return "El archivo no es una rutina ni un split de AppGym. Elige un archivo .json, .appgymroutine o .appgymsplit."
        case .unreadableFile:
            return "No se ha podido leer el archivo elegido. Comprueba que está descargado e inténtalo de nuevo."
        case .fileTooLarge:
            return "El archivo es demasiado grande para ser una rutina o un split de AppGym."
        case .notAnAppGymFile:
            return "El archivo no es una rutina ni un split de AppGym."
        case .backupFile:
            return "Este archivo es una copia de seguridad completa, no una rutina ni un split. Para restaurarla usa Ajustes → Copias de seguridad."
        }
    }
}

// MARK: - Resultado

/// Contenido reconocido dentro de un `.json`, ya validado.
enum SharedFileImportContent: Equatable {
    case routine(RoutineImportRequest)
    case split(SplitImportRequest)
}

// MARK: - Servicio

/// Reconoce rutinas y splits de AppGym guardados con la extensión `.json`.
///
/// Los archivos `.appgymroutine` y `.appgymsplit` son JSON por dentro: lo
/// único que cambia es la extensión. Aquí se decide el tipo leyendo el campo
/// `format` del contenido y se delega toda la validación en
/// `RoutineImportService` y `SplitImportService`, sin duplicar reglas.
///
/// No escribe en SwiftData: solo lee y valida.
enum SharedFileImportService {

    /// Mismo límite que el split, que es el formato más grande.
    static let maxFileSize: Int = SplitImportService.maxFileSize

    /// Tipos que ofrece el selector de archivos de Ajustes.
    static var allowedContentTypes: [UTType] {
        return [
            RoutineImportService.documentType,
            SplitImportService.documentType,
            .json
        ]
    }

    static func isJSONFile(_ url: URL) -> Bool {
        return url.isFileURL && url.pathExtension.lowercased() == "json"
    }

    /// Solo lo imprescindible para saber qué es el archivo.
    private struct FormatProbe: Decodable {
        let format: String?
        let sessions: [IgnoredValue]?
        let settings: IgnoredValue?
    }

    /// Acepta cualquier valor JSON sin interpretarlo.
    private struct IgnoredValue: Decodable {
        init(from decoder: Decoder) throws {}
    }

    // MARK: - Lectura

    /// Lee el `.json`, reconoce si es rutina o split y lo valida por completo.
    /// El acceso de seguridad se abre y se cierra aquí mismo.
    static func makeRequest(
        fromJSONFileAt url: URL,
        allowsOrganizationReplacement: Bool
    ) throws -> SharedFileImportContent {
        guard isJSONFile(url) else {
            throw SharedFileImportError.unsupportedFileType
        }

        let didAccess: Bool = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        if let size: Int = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
           size > maxFileSize {
            throw SharedFileImportError.fileTooLarge
        }

        let data: Data
        do {
            data = try RoutineImportService.readCoordinatedData(from: url)
        } catch {
            throw SharedFileImportError.unreadableFile
        }

        return try content(
            from: data,
            allowsOrganizationReplacement: allowsOrganizationReplacement
        )
    }

    /// Reconoce y valida el contenido ya leído. Separado de la lectura para
    /// poder probarlo sin archivos.
    static func content(
        from data: Data,
        allowsOrganizationReplacement: Bool
    ) throws -> SharedFileImportContent {
        guard data.count <= maxFileSize else {
            throw SharedFileImportError.fileTooLarge
        }

        let probe: FormatProbe
        do {
            probe = try JSONDecoder().decode(FormatProbe.self, from: data)
        } catch {
            throw SharedFileImportError.notAnAppGymFile
        }

        if probe.format == RoutineSharePayload.formatIdentifier {
            let payload: RoutineSharePayload = try RoutineImportService.decode(data: data)
            try RoutineImportService.validate(payload)
            return .routine(RoutineImportRequest(payload: payload))
        }

        if probe.format == RoutineSplitPayload.formatIdentifier {
            let payload: RoutineSplitPayload = try SplitImportService.decode(data: data)
            try SplitImportService.validate(payload)
            return .split(
                SplitImportRequest(
                    payload: payload,
                    allowsOrganizationReplacement: allowsOrganizationReplacement
                )
            )
        }

        // Las copias de seguridad no llevan `format`, pero sí sesiones y
        // ajustes: se avisa de dónde se restauran en lugar de un error
        // genérico.
        if probe.format == nil, probe.sessions != nil, probe.settings != nil {
            throw SharedFileImportError.backupFile
        }
        throw SharedFileImportError.notAnAppGymFile
    }
}
