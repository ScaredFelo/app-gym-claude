import Foundation

// MARK: - Frecuencia

/// Frecuencia del recordatorio de Evolución Física.
///
/// Es un valor de dominio: no depende de `UserNotifications` ni de la interfaz,
/// así que la programación y las pruebas pueden razonar sobre él sin tocar el
/// centro de notificaciones.
enum PhysicalProgressReminderFrequency: String, CaseIterable, Identifiable {
    case daily
    case weekly
    case monthly
    case custom

    var id: String { rawValue }

    /// Rótulo corto en mayúsculas, como el resto de códigos de la app.
    var title: String {
        switch self {
        case .daily: return "DIARIO"
        case .weekly: return "SEMANAL"
        case .monthly: return "MENSUAL"
        case .custom: return "PERSONALIZADO"
        }
    }
}

// MARK: - Preferencias

/// Preferencias del recordatorio de Evolución Física.
///
/// Se guardan en `UserDefaults` (son ajustes del dispositivo, no del archivo de
/// copia de seguridad) y se normalizan al construir el valor: ningún consumidor
/// puede recibir una hora fuera de rango, un intervalo de cero días ni un día
/// del mes inexistente.
struct PhysicalProgressReminderPreferences: Equatable {
    /// Hora por defecto del recordatorio.
    static let defaultHour: Int = 20
    static let defaultMinute: Int = 0

    /// Día por defecto del recordatorio semanal: lunes (`Calendar` usa
    /// `1` = domingo).
    static let defaultWeekday: Int = 2

    /// Día por defecto del recordatorio mensual.
    static let defaultDayOfMonth: Int = 1

    /// Intervalo por defecto del recordatorio personalizado.
    static let defaultIntervalDays: Int = 7

    /// Límites del intervalo personalizado: nunca cero ni negativo.
    static let intervalRange: ClosedRange<Int> = 1...60

    /// Límites del día del mes. Los meses cortos se resuelven al programar:
    /// el día 31 en febrero se convierte en el último día de febrero.
    static let dayOfMonthRange: ClosedRange<Int> = 1...31

    /// Nombres de los días en el orden de `Calendar` (1 = domingo).
    static let weekdayNames: [String] = [
        "Domingo",
        "Lunes",
        "Martes",
        "Miércoles",
        "Jueves",
        "Viernes",
        "Sábado"
    ]

    var isEnabled: Bool
    var frequency: PhysicalProgressReminderFrequency
    var hour: Int
    var minute: Int
    var weekday: Int
    var dayOfMonth: Int
    var intervalDays: Int
    /// Día desde el que se cuenta el intervalo personalizado. Se fija al
    /// activar el recordatorio o al cambiar de frecuencia y se conserva entre
    /// lanzamientos, para que el plan no se desplace en cada apertura.
    var anchor: Date

    init(
        isEnabled: Bool = false,
        frequency: PhysicalProgressReminderFrequency = .weekly,
        hour: Int = PhysicalProgressReminderPreferences.defaultHour,
        minute: Int = PhysicalProgressReminderPreferences.defaultMinute,
        weekday: Int = PhysicalProgressReminderPreferences.defaultWeekday,
        dayOfMonth: Int = PhysicalProgressReminderPreferences.defaultDayOfMonth,
        intervalDays: Int = PhysicalProgressReminderPreferences.defaultIntervalDays,
        anchor: Date = Date()
    ) {
        self.isEnabled = isEnabled
        self.frequency = frequency
        self.hour = min(max(hour, 0), 23)
        self.minute = min(max(minute, 0), 59)
        self.weekday = min(max(weekday, 1), 7)
        self.dayOfMonth = min(max(dayOfMonth, PhysicalProgressReminderPreferences.dayOfMonthRange.lowerBound), PhysicalProgressReminderPreferences.dayOfMonthRange.upperBound)
        self.intervalDays = min(max(intervalDays, PhysicalProgressReminderPreferences.intervalRange.lowerBound), PhysicalProgressReminderPreferences.intervalRange.upperBound)
        self.anchor = anchor
    }

    // MARK: Textos

    /// Hora en formato `HH:mm`.
    var formattedTime: String {
        return String(format: "%02d:%02d", hour, minute)
    }

    /// Nombre del día semanal elegido.
    var weekdayName: String {
        let index: Int = min(max(weekday, 1), 7) - 1
        return Self.weekdayNames[index]
    }

    /// Descripción de la frecuencia elegida, con la hora.
    var scheduleDescription: String {
        switch frequency {
        case .daily:
            return "Todos los días a las \(formattedTime)"
        case .weekly:
            return "\(weekdayName) a las \(formattedTime)"
        case .monthly:
            if dayOfMonth >= 29 {
                return "Día \(dayOfMonth) (o el último del mes) a las \(formattedTime)"
            }
            return "Día \(dayOfMonth) de cada mes a las \(formattedTime)"
        case .custom:
            return "Cada \(intervalDays) días a las \(formattedTime)"
        }
    }
}

// MARK: - Persistencia

extension PhysicalProgressReminderPreferences {
    /// Valor por defecto completo, con el ancla en el inicio del día actual.
    static func makeDefault(now: Date = Date(), calendar: Calendar = .current) -> PhysicalProgressReminderPreferences {
        return PhysicalProgressReminderPreferences(anchor: calendar.startOfDay(for: now))
    }

    /// Lee las preferencias guardadas. Un valor ausente o ilegible se sustituye
    /// por el valor por defecto de ese campo, sin perder los demás.
    static func load(
        from defaults: UserDefaults = .standard,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> PhysicalProgressReminderPreferences {
        if defaults.object(forKey: UserSettingsManager.physicalReminderEnabledKey) == nil,
           defaults.object(forKey: UserSettingsManager.physicalReminderFrequencyKey) == nil {
            return makeDefault(now: now, calendar: calendar)
        }

        let frequency: PhysicalProgressReminderFrequency =
            PhysicalProgressReminderFrequency(rawValue: defaults.string(forKey: UserSettingsManager.physicalReminderFrequencyKey) ?? "")
            ?? .weekly

        let anchorInterval: Double = defaults.object(forKey: UserSettingsManager.physicalReminderAnchorKey) != nil
            ? defaults.double(forKey: UserSettingsManager.physicalReminderAnchorKey)
            : calendar.startOfDay(for: now).timeIntervalSince1970

        return PhysicalProgressReminderPreferences(
            isEnabled: defaults.bool(forKey: UserSettingsManager.physicalReminderEnabledKey),
            frequency: frequency,
            hour: defaults.object(forKey: UserSettingsManager.physicalReminderHourKey) != nil
                ? defaults.integer(forKey: UserSettingsManager.physicalReminderHourKey)
                : PhysicalProgressReminderPreferences.defaultHour,
            minute: defaults.object(forKey: UserSettingsManager.physicalReminderMinuteKey) != nil
                ? defaults.integer(forKey: UserSettingsManager.physicalReminderMinuteKey)
                : PhysicalProgressReminderPreferences.defaultMinute,
            weekday: defaults.object(forKey: UserSettingsManager.physicalReminderWeekdayKey) != nil
                ? defaults.integer(forKey: UserSettingsManager.physicalReminderWeekdayKey)
                : PhysicalProgressReminderPreferences.defaultWeekday,
            dayOfMonth: defaults.object(forKey: UserSettingsManager.physicalReminderDayOfMonthKey) != nil
                ? defaults.integer(forKey: UserSettingsManager.physicalReminderDayOfMonthKey)
                : PhysicalProgressReminderPreferences.defaultDayOfMonth,
            intervalDays: defaults.object(forKey: UserSettingsManager.physicalReminderIntervalDaysKey) != nil
                ? defaults.integer(forKey: UserSettingsManager.physicalReminderIntervalDaysKey)
                : PhysicalProgressReminderPreferences.defaultIntervalDays,
            anchor: Date(timeIntervalSince1970: anchorInterval)
        )
    }

    /// Guarda las preferencias, ya normalizadas.
    func save(to defaults: UserDefaults = .standard) {
        defaults.set(isEnabled, forKey: UserSettingsManager.physicalReminderEnabledKey)
        defaults.set(frequency.rawValue, forKey: UserSettingsManager.physicalReminderFrequencyKey)
        defaults.set(hour, forKey: UserSettingsManager.physicalReminderHourKey)
        defaults.set(minute, forKey: UserSettingsManager.physicalReminderMinuteKey)
        defaults.set(weekday, forKey: UserSettingsManager.physicalReminderWeekdayKey)
        defaults.set(dayOfMonth, forKey: UserSettingsManager.physicalReminderDayOfMonthKey)
        defaults.set(intervalDays, forKey: UserSettingsManager.physicalReminderIntervalDaysKey)
        defaults.set(anchor.timeIntervalSince1970, forKey: UserSettingsManager.physicalReminderAnchorKey)
    }
}
