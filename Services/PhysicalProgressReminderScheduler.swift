import Foundation
import UserNotifications

// MARK: - Petición resuelta

/// Un recordatorio ya resuelto: identificador estable y fecha de disparo.
struct PhysicalProgressReminderRequest: Equatable {
    let identifier: String
    let fireDate: Date
}

// MARK: - Planificador

/// Calcula y programa los recordatorios de Evolución Física.
///
/// Dos responsabilidades separadas:
/// 1. **Cálculo puro**: `fireDates` y `requests` no tocan el centro de
///    notificaciones, así que las pruebas pueden fijar reloj y calendario.
/// 2. **Efectos**: `synchronize` y `cancelAll` sustituyen el plan completo a
///    través de dependencias inyectables.
///
/// El plan siempre usa los mismos identificadores (`PHYSICAL_PROGRESS_REMINDER.00`
/// … `…11`): volver a sincronizar con las mismas preferencias sustituye los
/// avisos en lugar de duplicarlos. El prefijo es propio, de modo que cancelar
/// el recordatorio nunca toca `REST_TIMER_END` ni otra notificación de la app.
final class PhysicalProgressReminderScheduler {
    /// Prefijo de los identificadores propios. Incluye el punto final para que
    /// la comparación no confunda prefijos parecidos.
    static let identifierPrefix: String = "PHYSICAL_PROGRESS_REMINDER."

    /// Ventana de avisos futuros. iOS limita a 64 las notificaciones pendientes
    /// por app; 12 deja margen de sobra para el aviso de descanso y cualquier
    /// otro uso futuro.
    static let maximumScheduled: Int = 12

    /// Horizonte base de búsqueda, en días. Cubre un año y sirve para diario,
    /// semanal y mensual: 12 avisos diarios, 12 semanales (84 días) y 12
    /// mensuales con día 31 (unos 372 días, porque los meses cortos acortan el
    /// hueco).
    static let baseHorizonDays: Int = 400

    /// Techo duro del horizonte, en días. Impide que un valor absurdo de las
    /// preferencias alargue el recorrido sin control.
    static let maximumHorizonDays: Int = 800

    /// Días que hay que recorrer para encontrar `maximumScheduled` avisos.
    ///
    /// Con un intervalo de N días, el primer aviso puede llegar hasta N−1 días
    /// después de hoy (según el ancla) y entre los 12 avisos hay 11 huecos más.
    /// El horizonte reserva los 12 huecos completos y uno de margen, así que
    /// N = 60 necesita 780 días.
    static func horizonDays(for preferences: PhysicalProgressReminderPreferences) -> Int {
        switch preferences.frequency {
        case .daily, .weekly, .monthly:
            return baseHorizonDays

        case .custom:
            let interval: Int = min(
                max(preferences.intervalDays, PhysicalProgressReminderPreferences.intervalRange.lowerBound),
                PhysicalProgressReminderPreferences.intervalRange.upperBound
            )
            let days: Int = interval * (maximumScheduled + 1)
            return min(max(days, baseHorizonDays), maximumHorizonDays)
        }
    }

    /// Título y cuerpo únicos del recordatorio.
    static let notificationTitle: String = "EVOLUCIÓN FÍSICA"
    static let notificationBody: String = "Es un buen momento para registrar tus fotografías de progreso."

    /// Resultado de una sincronización.
    enum Outcome: Equatable {
        case disabled
        case permissionDenied
        case scheduled(count: Int)
        case failed
    }

    /// Efectos externos, inyectables en las pruebas.
    struct Dependencies {
        var add: (PhysicalProgressReminderRequest, @escaping (Error?) -> Void) -> Void
        var removePending: ([String]) -> Void
        var now: () -> Date
        var calendar: () -> Calendar

        static var live: Dependencies {
            return Dependencies(
                add: { request, completion in
                    let content: UNMutableNotificationContent = UNMutableNotificationContent()
                    content.title = PhysicalProgressReminderScheduler.notificationTitle
                    content.body = PhysicalProgressReminderScheduler.notificationBody
                    content.sound = UNNotificationSound.default
                    // Sin la capability "Time Sensitive" el aviso se entrega
                    // como `.active`: un recordatorio no debe saltar Enfoque.
                    content.interruptionLevel = .active

                    let calendar: Calendar = Calendar.current
                    var components: DateComponents = calendar.dateComponents(
                        [.year, .month, .day, .hour, .minute],
                        from: request.fireDate
                    )
                    components.second = 0

                    let trigger: UNCalendarNotificationTrigger = UNCalendarNotificationTrigger(
                        dateMatching: components,
                        repeats: false
                    )
                    let notification: UNNotificationRequest = UNNotificationRequest(
                        identifier: request.identifier,
                        content: content,
                        trigger: trigger
                    )
                    UNUserNotificationCenter.current().add(notification, withCompletionHandler: completion)
                },
                removePending: { identifiers in
                    UNUserNotificationCenter.current().removePendingNotificationRequests(
                        withIdentifiers: identifiers
                    )
                },
                now: Date.init,
                calendar: { Calendar.current }
            )
        }
    }

    private let dependencies: Dependencies

    init(dependencies: Dependencies = .live) {
        self.dependencies = dependencies
    }

    // MARK: Identificadores

    /// Identificador estable de la posición `index` del plan.
    static func identifier(index: Int) -> String {
        return String(format: "%@%02d", identifierPrefix, index)
    }

    /// Todos los identificadores propios, ocupen o no una posición del plan.
    static func identifiers(count: Int = maximumScheduled) -> [String] {
        return (0..<max(0, count)).map { (index: Int) -> String in identifier(index: index) }
    }

    /// Indica si un identificador pertenece a este recordatorio.
    static func isReminderIdentifier(_ identifier: String) -> Bool {
        return identifier.hasPrefix(identifierPrefix)
    }

    // MARK: Cálculo puro

    /// Fechas de disparo futuras, en orden ascendente y sin duplicados.
    ///
    /// Se recorre día a día desde hoy, así que el cálculo es el mismo para las
    /// cuatro frecuencias y los meses cortos se resuelven sin inventar fechas:
    /// el día 31 solo coincide con un día que exista en ese mes.
    func fireDates(
        preferences: PhysicalProgressReminderPreferences,
        now: Date? = nil,
        calendar: Calendar? = nil
    ) -> [Date] {
        let referenceNow: Date = now ?? dependencies.now()
        let referenceCalendar: Calendar = calendar ?? dependencies.calendar()
        let startOfToday: Date = referenceCalendar.startOfDay(for: referenceNow)
        let anchorDay: Date = referenceCalendar.startOfDay(for: preferences.anchor)

        var dates: [Date] = []
        let horizon: Int = Self.horizonDays(for: preferences)

        for offset in 0..<horizon {
            guard dates.count < Self.maximumScheduled else { break }
            guard let dayStart: Date = referenceCalendar.date(byAdding: .day, value: offset, to: startOfToday) else {
                break
            }
            guard matches(
                dayStart: dayStart,
                preferences: preferences,
                anchorDay: anchorDay,
                calendar: referenceCalendar
            ) else { continue }

            guard let fireDate: Date = referenceCalendar.date(
                bySettingHour: preferences.hour,
                minute: preferences.minute,
                second: 0,
                of: dayStart
            ) else { continue }

            // La hora de hoy ya pasada no se recupera: el primer aviso es el
            // siguiente día que cumpla la frecuencia.
            guard fireDate > referenceNow else { continue }
            dates.append(fireDate)
        }

        return dates
    }

    /// Peticiones con identificadores estables, listas para programar.
    func requests(
        preferences: PhysicalProgressReminderPreferences,
        now: Date? = nil,
        calendar: Calendar? = nil
    ) -> [PhysicalProgressReminderRequest] {
        return fireDates(preferences: preferences, now: now, calendar: calendar)
            .enumerated()
            .map { (index: Int, date: Date) -> PhysicalProgressReminderRequest in
                PhysicalProgressReminderRequest(identifier: Self.identifier(index: index), fireDate: date)
            }
    }

    /// Decide si un día concreto cumple la frecuencia elegida.
    private func matches(
        dayStart: Date,
        preferences: PhysicalProgressReminderPreferences,
        anchorDay: Date,
        calendar: Calendar
    ) -> Bool {
        switch preferences.frequency {
        case .daily:
            return true

        case .weekly:
            return calendar.component(.weekday, from: dayStart) == preferences.weekday

        case .monthly:
            let day: Int = calendar.component(.day, from: dayStart)
            let monthLength: Int = calendar.range(of: .day, in: .month, for: dayStart)?.count ?? 31
            // El día 31 en un mes de 30 días se resuelve como el día 30, y en
            // febrero como su último día. Nunca se programa una fecha inexistente.
            let target: Int = min(preferences.dayOfMonth, monthLength)
            return day == target

        case .custom:
            let elapsed: Int = calendar.dateComponents([.day], from: anchorDay, to: dayStart).day ?? 0
            guard elapsed >= 0, preferences.intervalDays > 0 else { return false }
            return elapsed % preferences.intervalDays == 0
        }
    }

    // MARK: Efectos

    /// Cancela todos los recordatorios propios, sin tocar otras notificaciones.
    func cancelAll() {
        dependencies.removePending(Self.identifiers())
    }

    /// Sustituye el plan completo. Es idempotente: ejecutarla dos veces con las
    /// mismas preferencias deja las mismas peticiones y ningún duplicado.
    ///
    /// - Parameter isAuthorized: solo se programa cuando el permiso permite
    ///   entregar avisos. Sin permiso, el plan anterior se retira.
    func synchronize(
        preferences: PhysicalProgressReminderPreferences,
        isAuthorized: Bool,
        completion: ((Outcome) -> Void)? = nil
    ) {
        // Retirar el plan anterior antes de programar el nuevo evita que queden
        // posiciones antiguas (por ejemplo, al pasar de 12 avisos a 3).
        dependencies.removePending(Self.identifiers())

        guard preferences.isEnabled else {
            completion?(.disabled)
            return
        }

        guard isAuthorized else {
            completion?(.permissionDenied)
            return
        }

        let requests: [PhysicalProgressReminderRequest] = self.requests(preferences: preferences)
        guard !requests.isEmpty else {
            completion?(.scheduled(count: 0))
            return
        }

        let accumulator: AddAccumulator = AddAccumulator(remaining: requests.count)
        for request in requests {
            dependencies.add(request) { (error: Error?) in
                if error != nil {
                    accumulator.markFailure()
                }
                if accumulator.finishOne() {
                    completion?(accumulator.hasFailure ? .failed : .scheduled(count: requests.count))
                }
            }
        }
    }
}

/// Cuenta los registros pendientes de una sincronización. La sincronización
/// termina una sola vez, cuando el centro de notificaciones ha respondido a
/// todas las peticiones.
private final class AddAccumulator {
    private let lock: NSLock = NSLock()
    private var remaining: Int
    private var didFail: Bool = false
    private var didFinish: Bool = false

    init(remaining: Int) {
        self.remaining = remaining
    }

    var hasFailure: Bool {
        lock.lock()
        defer { lock.unlock() }
        return didFail
    }

    func markFailure() {
        lock.lock()
        didFail = true
        lock.unlock()
    }

    /// Devuelve `true` cuando es la última respuesta y debe informarse.
    func finishOne() -> Bool {
        lock.lock()
        defer { lock.unlock() }

        remaining -= 1
        guard remaining <= 0, !didFinish else { return false }
        didFinish = true
        return true
    }
}
