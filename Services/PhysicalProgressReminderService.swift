import Combine
import Foundation
import UserNotifications

// MARK: - Autorización

/// Estado del permiso de notificaciones, en términos del dominio.
///
/// `UNAuthorizationStatus` no se puede construir en las pruebas, así que la
/// decisión vive aquí y el servicio solo traduce el estado real.
enum PhysicalProgressReminderAuthorization: Equatable {
    case notDetermined
    case authorized
    case provisional
    case ephemeral
    case denied

    /// Indica si iOS puede entregar los avisos con este permiso.
    var canDeliver: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral:
            return true
        case .notDetermined, .denied:
            return false
        }
    }

    /// Indica si todavía se puede pedir el permiso al usuario.
    var canRequest: Bool {
        return self == .notDetermined
    }

    var statusText: String {
        switch self {
        case .notDetermined:
            return "Permiso de notificaciones sin solicitar"
        case .authorized:
            return "Notificaciones autorizadas"
        case .provisional:
            return "Notificaciones autorizadas de forma provisional"
        case .ephemeral:
            return "Notificaciones autorizadas temporalmente"
        case .denied:
            return "Notificaciones denegadas en Ajustes de iOS"
        }
    }

    static func from(_ status: UNAuthorizationStatus) -> PhysicalProgressReminderAuthorization {
        switch status {
        case .notDetermined:
            return .notDetermined
        case .authorized:
            return .authorized
        case .provisional:
            return .provisional
        case .ephemeral:
            return .ephemeral
        case .denied:
            return .denied
        @unknown default:
            return .denied
        }
    }
}

// MARK: - Resultado

/// Resultado de aplicar un cambio de preferencias.
enum PhysicalProgressReminderOutcome: Equatable {
    case disabled
    case permissionDenied
    case permissionNotRequested
    case scheduled(count: Int)
    case failed
}

// MARK: - Servicio

/// Orquesta permiso, preferencias y planificación del recordatorio de
/// Evolución Física.
///
/// No conoce SwiftData, ni las fotografías, ni el temporizador de descanso:
/// solo escribe sus claves de `UserDefaults` y programa notificaciones con su
/// propio prefijo de identificador.
final class PhysicalProgressReminderService {
    static let shared: PhysicalProgressReminderService = PhysicalProgressReminderService()

    /// Efectos externos, inyectables en las pruebas.
    struct Dependencies {
        var authorizationStatus: (@escaping (PhysicalProgressReminderAuthorization) -> Void) -> Void
        var requestAuthorization: (@escaping (Bool) -> Void) -> Void
        var scheduler: PhysicalProgressReminderScheduler
        var now: () -> Date
        var calendar: () -> Calendar
        var savePreferences: (PhysicalProgressReminderPreferences) -> Void
        var loadPreferences: (Date, Calendar) -> PhysicalProgressReminderPreferences

        static var live: Dependencies {
            return Dependencies(
                authorizationStatus: { completion in
                    UNUserNotificationCenter.current().getNotificationSettings { settings in
                        completion(PhysicalProgressReminderAuthorization.from(settings.authorizationStatus))
                    }
                },
                requestAuthorization: { completion in
                    UNUserNotificationCenter.current().requestAuthorization(
                        options: [.alert, .sound]
                    ) { granted, error in
                        if let error {
                            print("[Evolución Física] Error solicitando permiso de notificaciones: \(error.localizedDescription)")
                        }
                        completion(granted)
                    }
                },
                scheduler: PhysicalProgressReminderScheduler(),
                now: Date.init,
                calendar: { Calendar.current },
                savePreferences: { preferences in
                    preferences.save()
                },
                loadPreferences: { now, calendar in
                    PhysicalProgressReminderPreferences.load(now: now, calendar: calendar)
                }
            )
        }
    }

    private let dependencies: Dependencies

    init(dependencies: Dependencies = .live) {
        self.dependencies = dependencies
    }

    // MARK: Consulta

    /// Lee el permiso actual y deja el plan coherente con él.
    ///
    /// Si el permiso se ha retirado desde Ajustes de iOS, retira los avisos
    /// propios: un recordatorio que no se puede entregar no debe quedar
    /// programado.
    func refreshAuthorization(
        completion: ((PhysicalProgressReminderAuthorization) -> Void)? = nil
    ) {
        dependencies.authorizationStatus { [weak self] status in
            guard let self else {
                completion?(.notDetermined)
                return
            }

            if !status.canDeliver {
                self.dependencies.scheduler.cancelAll()
            }
            completion?(status)
        }
    }

    // MARK: Activación

    /// Activa o desactiva el recordatorio.
    ///
    /// Al activarlo por primera vez pide el permiso (nunca al arrancar la app).
    /// Si el usuario lo deniega, el recordatorio **no** queda activo y las
    /// preferencias guardadas siguen en `isEnabled == false`.
    func setEnabled(
        _ isEnabled: Bool,
        preferences: PhysicalProgressReminderPreferences,
        completion: ((PhysicalProgressReminderPreferences, PhysicalProgressReminderOutcome) -> Void)? = nil
    ) {
        var updated: PhysicalProgressReminderPreferences = preferences
        updated.isEnabled = isEnabled

        guard isEnabled else {
            dependencies.savePreferences(updated)
            dependencies.scheduler.cancelAll()
            completion?(updated, .disabled)
            return
        }

        let searchAnchor: Date = dependencies.calendar().startOfDay(for: dependencies.now())
        if preferences.frequency == .custom || !preferences.isEnabled {
            updated.anchor = searchAnchor
        }

        dependencies.authorizationStatus { [weak self] status in
            guard let self else {
                completion?(updated, .failed)
                return
            }

            switch status {
            case .denied:
                var denied: PhysicalProgressReminderPreferences = updated
                denied.isEnabled = false
                self.save(denied)
                completion?(denied, .permissionDenied)

            case .authorized, .provisional, .ephemeral:
                self.save(updated)
                self.dependencies.scheduler.synchronize(
                    preferences: updated,
                    isAuthorized: true
                ) { outcome in
                    completion?(updated, Self.outcome(from: outcome))
                }

            case .notDetermined:
                self.dependencies.requestAuthorization { granted in
                    guard granted else {
                        var denied: PhysicalProgressReminderPreferences = updated
                        denied.isEnabled = false
                        self.save(denied)
                        completion?(denied, .permissionDenied)
                        return
                    }

                    self.dependencies.authorizationStatus { refreshed in
                        guard refreshed.canDeliver else {
                            var denied: PhysicalProgressReminderPreferences = updated
                            denied.isEnabled = false
                            self.save(denied)
                            completion?(denied, .permissionDenied)
                            return
                        }

                        self.save(updated)
                        self.dependencies.scheduler.synchronize(
                            preferences: updated,
                            isAuthorized: true
                        ) { outcome in
                            completion?(updated, Self.outcome(from: outcome))
                        }
                    }
                }
            }
        }
    }

    // MARK: Cambios de frecuencia, hora o intervalo

    /// Aplica preferencias ya editadas en la interfaz y reprograma.
    ///
    /// Cambiar de frecuencia o de intervalo reinicia el ancla del plan
    /// personalizado para que la cuenta empiece hoy y no arrastre una fase
    /// antigua. Un cambio de hora solo mueve los avisos.
    func apply(
        _ preferences: PhysicalProgressReminderPreferences,
        completion: ((PhysicalProgressReminderPreferences, PhysicalProgressReminderOutcome) -> Void)? = nil
    ) {
        let updated: PhysicalProgressReminderPreferences = preferences

        if !preferences.isEnabled {
            save(updated)
            dependencies.scheduler.cancelAll()
            completion?(updated, .disabled)
            return
        }

        dependencies.authorizationStatus { [weak self] status in
            guard let self else {
                completion?(updated, .failed)
                return
            }

            guard status.canDeliver else {
                self.dependencies.scheduler.cancelAll()
                completion?(updated, .permissionDenied)
                return
            }

            self.save(updated)
            self.dependencies.scheduler.synchronize(
                preferences: updated,
                isAuthorized: true
            ) { outcome in
                completion?(updated, Self.outcome(from: outcome))
            }
        }
    }

    /// Replanifica al arrancar o al volver a la app. No pide permiso ni cambia
    /// preferencias: solo mantiene la ventana de avisos futuros.
    func synchronizeOnLaunch() {
        let preferences: PhysicalProgressReminderPreferences = dependencies.loadPreferences(
            dependencies.now(),
            dependencies.calendar()
        )
        guard preferences.isEnabled else { return }

        dependencies.authorizationStatus { [weak self] status in
            guard let self else { return }
            self.dependencies.scheduler.synchronize(
                preferences: preferences,
                isAuthorized: status.canDeliver
            )
        }
    }

    /// Desactiva el recordatorio y retira solo sus avisos.
    func cancelReminders() {
        dependencies.scheduler.cancelAll()
    }

    // MARK: Internos

    private func save(_ preferences: PhysicalProgressReminderPreferences) {
        dependencies.savePreferences(preferences)
    }

    private static func outcome(from outcome: PhysicalProgressReminderScheduler.Outcome) -> PhysicalProgressReminderOutcome {
        switch outcome {
        case .disabled:
            return .disabled
        case .permissionDenied:
            return .permissionDenied
        case .scheduled(let count):
            return .scheduled(count: count)
        case .failed:
            return .failed
        }
    }
}

// MARK: - Navegación al tocar el aviso

/// Petición compartida de abrir Evolución Física.
///
/// El delegado de notificaciones no conoce la jerarquía de pantallas: solo
/// incrementa un contador. Las vistas reaccionan al cambio, así que el toque
/// abre la sección sin iniciar la cámara ni escribir ningún registro.
///
/// El cambio se publica siempre en el hilo principal: los callbacks de
/// `UNUserNotificationCenter` llegan en una cola de fondo.
final class PhysicalProgressReminderRouter: ObservableObject {
    static let shared: PhysicalProgressReminderRouter = PhysicalProgressReminderRouter()

    /// Número de toques recibidos. Un cambio de valor abre la sección.
    @Published private(set) var openRequestCount: Int = 0

    init() {}

    func requestOpen() {
        if Thread.isMainThread {
            openRequestCount &+= 1
            return
        }

        DispatchQueue.main.async { [weak self] in
            self?.openRequestCount &+= 1
        }
    }
}
