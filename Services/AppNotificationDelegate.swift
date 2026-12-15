import Foundation
import UserNotifications

// MARK: - Decisión de presentación

/// Decide qué hacer con un aviso cuando llega. Es lógica pura para poder
/// probarla sin construir un `UNNotification`, que no tiene inicializador
/// público.
enum AppNotificationPresentation {
    /// Opciones de presentación en primer plano.
    ///
    /// El recordatorio de Evolución Física se muestra con banda y sonido; el
    /// aviso de fin de descanso conserva el comportamiento anterior (no se
    /// presenta en primer plano, porque la app ya muestra su propio temporizador
    /// y una banda duplicaría el aviso).
    static func options(forIdentifier identifier: String) -> UNNotificationPresentationOptions {
        if PhysicalProgressReminderScheduler.isReminderIdentifier(identifier) {
            return [.banner, .list, .sound]
        }
        return []
    }

    /// Indica si tocar el aviso debe abrir Evolución Física.
    static func opensPhysicalProgress(forIdentifier identifier: String) -> Bool {
        return PhysicalProgressReminderScheduler.isReminderIdentifier(identifier)
    }
}

// MARK: - Delegado

/// Delegado único del centro de notificaciones de AppGym.
///
/// Antes de esta fase la app no tenía delegado: con la app abierta, iOS no
/// presentaba ningún aviso. El delegado conserva ese comportamiento para el
/// descanso y añade la presentación del recordatorio de Evolución Física.
final class AppNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared: AppNotificationDelegate = AppNotificationDelegate()

    override init() {
        super.init()
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler(
            AppNotificationPresentation.options(forIdentifier: notification.request.identifier)
        )
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let identifier: String = response.notification.request.identifier
        if AppNotificationPresentation.opensPhysicalProgress(forIdentifier: identifier) {
            // El router publica el cambio en el hilo principal.
            PhysicalProgressReminderRouter.shared.requestOpen()
        }

        completionHandler()
    }
}
