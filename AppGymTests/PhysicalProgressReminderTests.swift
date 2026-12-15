import XCTest
import UserNotifications
@testable import AppGym

// MARK: - Recordatorios de Evolución Física

/// Pruebas deterministas del recordatorio de Evolución Física.
///
/// Ni el reloj ni el calendario son los del dispositivo: todas las fechas se
/// calculan sobre un calendario gregoriano en UTC con una fecha fija. El centro
/// de notificaciones se sustituye por un registrador, así que ninguna prueba
/// pide permisos reales ni escribe avisos en el simulador.
final class PhysicalProgressReminderTests: XCTestCase {

    // MARK: Calendario y fechas fijas

    private func makeCalendar() -> Calendar {
        var calendar: Calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        calendar.locale = Locale(identifier: "es_ES")
        calendar.firstWeekday = 2
        return calendar
    }

    private func date(
        _ year: Int,
        _ month: Int,
        _ day: Int,
        _ hour: Int = 0,
        _ minute: Int = 0
    ) -> Date {
        var components: DateComponents = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        components.hour = hour
        components.minute = minute
        return makeCalendar().date(from: components)!
    }

    /// Jueves 10 de diciembre de 2026, 09:00 UTC.
    private var referenceNow: Date { return date(2026, 12, 10, 9, 0) }

    private func dayKeys(_ dates: [Date], calendar: Calendar) -> [String] {
        return dates.map { (date: Date) -> String in
            let components: DateComponents = calendar.dateComponents([.year, .month, .day], from: date)
            return String(format: "%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
        }
    }

    // MARK: - Registradores

    private final class SchedulerRecorder {
        var added: [PhysicalProgressReminderRequest] = []
        var removedPending: [[String]] = []
        var failAdds: Bool = false

        var removedIdentifiers: [String] {
            return removedPending.flatMap { $0 }
        }
    }

    private func makeScheduler(recorder: SchedulerRecorder) -> PhysicalProgressReminderScheduler {
        let dependencies: PhysicalProgressReminderScheduler.Dependencies = PhysicalProgressReminderScheduler.Dependencies(
            add: { request, completion in
                recorder.added.append(request)
                completion(recorder.failAdds ? NSError(domain: "test", code: 1) : nil)
            },
            removePending: { identifiers in
                recorder.removedPending.append(identifiers)
            },
            now: { self.referenceNow },
            calendar: { self.makeCalendar() }
        )
        return PhysicalProgressReminderScheduler(dependencies: dependencies)
    }

    private final class AuthorizationStub {
        var status: PhysicalProgressReminderAuthorization = .notDetermined
        var grantsOnRequest: Bool = true
        var statusReads: Int = 0
        var requests: Int = 0
    }

    private func makeService(
        scheduler: PhysicalProgressReminderScheduler,
        authorization: AuthorizationStub,
        saved: @escaping (PhysicalProgressReminderPreferences) -> Void,
        loaded: @escaping () -> PhysicalProgressReminderPreferences = {
            PhysicalProgressReminderPreferences(isEnabled: false)
        }
    ) -> PhysicalProgressReminderService {
        let dependencies: PhysicalProgressReminderService.Dependencies = PhysicalProgressReminderService.Dependencies(
            authorizationStatus: { completion in
                authorization.statusReads += 1
                completion(authorization.status)
            },
            requestAuthorization: { completion in
                authorization.requests += 1
                if authorization.grantsOnRequest {
                    authorization.status = .authorized
                }
                completion(authorization.grantsOnRequest)
            },
            scheduler: scheduler,
            now: { self.referenceNow },
            calendar: { self.makeCalendar() },
            savePreferences: saved,
            loadPreferences: { _, _ in loaded() }
        )
        return PhysicalProgressReminderService(dependencies: dependencies)
    }

    // MARK: - A. Valores predeterminados

    func testDefaultPreferencesAreDisabledAt20:00() {
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences.makeDefault(
            now: referenceNow,
            calendar: makeCalendar()
        )

        XCTAssertFalse(preferences.isEnabled)
        XCTAssertEqual(preferences.frequency, .weekly)
        XCTAssertEqual(preferences.hour, 20)
        XCTAssertEqual(preferences.minute, 0)
        XCTAssertEqual(preferences.formattedTime, "20:00")
        XCTAssertEqual(preferences.intervalDays, 7)
        XCTAssertEqual(preferences.weekday, 2)
        XCTAssertEqual(preferences.weekdayName, "Lunes")
        XCTAssertEqual(preferences.dayOfMonth, 1)
        XCTAssertEqual(preferences.scheduleDescription, "Lunes a las 20:00")
    }

    func testPreferencesNormaliseOutOfRangeValues() {
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            frequency: .custom,
            hour: 26,
            minute: -4,
            weekday: 9,
            dayOfMonth: 40,
            intervalDays: 0
        )

        XCTAssertEqual(preferences.hour, 23)
        XCTAssertEqual(preferences.minute, 0)
        XCTAssertEqual(preferences.weekday, 7)
        XCTAssertEqual(preferences.dayOfMonth, 31)
        XCTAssertEqual(preferences.intervalDays, 1)

        let tooLarge: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(intervalDays: 500)
        XCTAssertEqual(tooLarge.intervalDays, 60)

        let negative: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(intervalDays: -30)
        XCTAssertEqual(negative.intervalDays, 1)
    }

    // MARK: - B. Persistencia

    func testPreferencesSurviveARelaunch() throws {
        let suiteName: String = "PhysicalProgressReminderTests.\(UUID().uuidString)"
        let defaults: UserDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let stored: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 7,
            minute: 45,
            weekday: 4,
            dayOfMonth: 12,
            intervalDays: 5,
            anchor: date(2026, 12, 1)
        )
        stored.save(to: defaults)

        let loaded: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences.load(
            from: defaults,
            now: referenceNow,
            calendar: makeCalendar()
        )

        XCTAssertTrue(loaded.isEnabled)
        XCTAssertEqual(loaded.frequency, .custom)
        XCTAssertEqual(loaded.hour, 7)
        XCTAssertEqual(loaded.minute, 45)
        XCTAssertEqual(loaded.weekday, 4)
        XCTAssertEqual(loaded.dayOfMonth, 12)
        XCTAssertEqual(loaded.intervalDays, 5)
        XCTAssertEqual(loaded.anchor, date(2026, 12, 1))
    }

    func testStoredIntervalOutsideTheRangeIsClampedOnLoad() throws {
        let suiteName: String = "PhysicalProgressReminderTests.\(UUID().uuidString)"
        let defaults: UserDefaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(true, forKey: UserSettingsManager.physicalReminderEnabledKey)
        defaults.set(-8, forKey: UserSettingsManager.physicalReminderIntervalDaysKey)
        defaults.set(0, forKey: UserSettingsManager.physicalReminderHourKey)

        let loaded: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences.load(
            from: defaults,
            now: referenceNow,
            calendar: makeCalendar()
        )

        XCTAssertEqual(loaded.intervalDays, 1)
        XCTAssertEqual(loaded.hour, 0)
    }

    // MARK: - C. Fechas: diario

    func testDailyScheduleUsesTheConfiguredTime() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily,
            hour: 20,
            minute: 0,
            anchor: date(2026, 12, 10)
        )

        let dates: [Date] = scheduler.fireDates(preferences: preferences, now: referenceNow)

        XCTAssertEqual(dates.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(dayKeys(dates, calendar: makeCalendar()).first, "2026-12-10")
        XCTAssertEqual(dayKeys(dates, calendar: makeCalendar()).last, "2026-12-21")
        for date in dates {
            let components: DateComponents = makeCalendar().dateComponents([.hour, .minute], from: date)
            XCTAssertEqual(components.hour, 20)
            XCTAssertEqual(components.minute, 0)
        }
    }

    func testDailyScheduleSkipsTheHourThatAlreadyPassed() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily,
            hour: 20,
            minute: 0
        )

        let dates: [Date] = scheduler.fireDates(
            preferences: preferences,
            now: date(2026, 12, 10, 21, 0)
        )

        XCTAssertEqual(dayKeys(dates, calendar: makeCalendar()).first, "2026-12-11")
    }

    // MARK: - D. Fechas: semanal

    func testWeeklyScheduleKeepsTheChosenWeekday() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .weekly,
            hour: 20,
            minute: 0,
            weekday: 2
        )

        let dates: [Date] = scheduler.fireDates(preferences: preferences, now: referenceNow)

        XCTAssertEqual(dates.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(dayKeys(dates, calendar: makeCalendar()).first, "2026-12-14")

        for date in dates {
            XCTAssertEqual(makeCalendar().component(.weekday, from: date), 2)
            XCTAssertEqual(makeCalendar().component(.hour, from: date), 20)
        }

        // Una semana exacta entre avisos consecutivos.
        for index in 1..<dates.count {
            XCTAssertEqual(dates[index].timeIntervalSince(dates[index - 1]), 7 * 24 * 60 * 60, accuracy: 1.0)
        }
    }

    // MARK: - E. Fechas: mensual

    func testMonthlyScheduleUsesTheChosenDay() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .monthly,
            hour: 20,
            minute: 0,
            dayOfMonth: 15
        )

        let dates: [Date] = scheduler.fireDates(preferences: preferences, now: referenceNow)

        XCTAssertEqual(dayKeys(dates, calendar: makeCalendar()).prefix(3).map { $0 }, ["2026-12-15", "2027-01-15", "2027-02-15"])
    }

    func testMonthlyScheduleResolvesShortMonths() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .monthly,
            hour: 20,
            minute: 0,
            dayOfMonth: 31
        )

        let dates: [Date] = scheduler.fireDates(
            preferences: preferences,
            now: date(2027, 1, 5, 9, 0),
            calendar: calendar
        )

        let keys: [String] = dayKeys(dates, calendar: calendar)
        XCTAssertEqual(keys.prefix(5).map { $0 }, [
            "2027-01-31",
            "2027-02-28",
            "2027-03-31",
            "2027-04-30",
            "2027-05-31"
        ])

        // Ningún aviso cae en un día inexistente.
        for date in dates {
            let range: Range<Int> = calendar.range(of: .day, in: .month, for: date)!
            XCTAssertLessThanOrEqual(calendar.component(.day, from: date), range.count)
        }
    }

    func testMonthlyScheduleResolvesFebruaryInALeapYear() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .monthly,
            hour: 20,
            minute: 0,
            dayOfMonth: 30
        )

        let dates: [Date] = scheduler.fireDates(
            preferences: preferences,
            now: date(2028, 1, 31, 21, 0),
            calendar: calendar
        )

        XCTAssertEqual(dayKeys(dates, calendar: calendar).prefix(3).map { $0 }, ["2028-02-29", "2028-03-30", "2028-04-30"])
    }

    // MARK: - F. Fechas: personalizado

    func testCustomScheduleKeepsTheIntervalFromTheAnchor() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 20,
            minute: 0,
            intervalDays: 3,
            anchor: date(2026, 12, 10)
        )

        let dates: [Date] = scheduler.fireDates(preferences: preferences, now: referenceNow, calendar: calendar)

        XCTAssertEqual(dayKeys(dates, calendar: calendar).prefix(4).map { $0 }, [
            "2026-12-10",
            "2026-12-13",
            "2026-12-16",
            "2026-12-19"
        ])

        for index in 1..<dates.count {
            XCTAssertEqual(dates[index].timeIntervalSince(dates[index - 1]), 3 * 24 * 60 * 60, accuracy: 1.0)
        }
    }

    func testCustomScheduleDoesNotRestartWhenTheAppReopens() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 20,
            minute: 0,
            intervalDays: 3,
            anchor: date(2026, 12, 1)
        )

        let dates: [Date] = scheduler.fireDates(
            preferences: preferences,
            now: date(2026, 12, 10, 21, 0),
            calendar: calendar
        )

        // El ancla manda: 1, 4, 7, 10… y el aviso del día 10 ya ha pasado.
        XCTAssertEqual(dayKeys(dates, calendar: calendar).first, "2026-12-13")
    }

    // MARK: - F2. Horizonte del intervalo máximo (03.1)

    func testCustomIntervalOf60DaysStillProducesTwelveReminders() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 20,
            minute: 0,
            intervalDays: 60,
            anchor: date(2026, 12, 10)
        )

        let dates: [Date] = scheduler.fireDates(preferences: preferences, now: referenceNow, calendar: calendar)

        XCTAssertEqual(dates.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(dayKeys(dates, calendar: calendar).first, "2026-12-10")
        XCTAssertEqual(PhysicalProgressReminderScheduler.horizonDays(for: preferences), 780)

        // El último aviso cae dentro del horizonte calculado.
        let lastOffset: Int = calendar.dateComponents(
            [.day],
            from: calendar.startOfDay(for: referenceNow),
            to: dates[dates.count - 1]
        ).day ?? 0
        XCTAssertLessThan(lastOffset, PhysicalProgressReminderScheduler.horizonDays(for: preferences))
    }

    func testCustomIntervalOf60DaysKeepsExactly60DaysBetweenReminders() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 20,
            minute: 0,
            intervalDays: 60,
            anchor: date(2026, 12, 10)
        )

        let dates: [Date] = scheduler.fireDates(preferences: preferences, now: referenceNow, calendar: calendar)

        XCTAssertEqual(dates.count, PhysicalProgressReminderScheduler.maximumScheduled)
        for index in 1..<dates.count {
            XCTAssertEqual(dates[index].timeIntervalSince(dates[index - 1]), 60 * 24 * 60 * 60, accuracy: 1.0)
        }
    }

    func testCustomIntervalOfOneDayProducesTwelveReminders() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 20,
            minute: 0,
            intervalDays: 1,
            anchor: date(2026, 12, 10)
        )

        let dates: [Date] = scheduler.fireDates(preferences: preferences, now: referenceNow, calendar: calendar)

        XCTAssertEqual(dates.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(dayKeys(dates, calendar: calendar).first, "2026-12-10")
        XCTAssertEqual(dayKeys(dates, calendar: calendar).last, "2026-12-21")
        XCTAssertEqual(PhysicalProgressReminderScheduler.horizonDays(for: preferences), PhysicalProgressReminderScheduler.baseHorizonDays)
    }

    func testCustomIntervalSkipsTheHourThatAlreadyPassed() throws {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let calendar: Calendar = makeCalendar()
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 20,
            minute: 0,
            intervalDays: 60,
            anchor: date(2026, 12, 10)
        )

        let dates: [Date] = scheduler.fireDates(
            preferences: preferences,
            now: date(2026, 12, 10, 21, 0),
            calendar: calendar
        )

        // El ancla del 10/12 a las 20:00 ya pasó: el primero es el día 60.
        let expected: Date = try XCTUnwrap(calendar.date(byAdding: .day, value: 60, to: date(2026, 12, 10)))
        XCTAssertEqual(dates.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(dayKeys(dates, calendar: calendar).first, dayKeys([expected], calendar: calendar).first)
    }

    func testDailyWeeklyAndMonthlyKeepTheBaseHorizon() {
        let daily: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true, frequency: .daily, hour: 20, minute: 0
        )
        let weekly: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true, frequency: .weekly, hour: 20, minute: 0, weekday: 2
        )
        let monthly: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true, frequency: .monthly, hour: 20, minute: 0, dayOfMonth: 31
        )

        XCTAssertEqual(PhysicalProgressReminderScheduler.horizonDays(for: daily), 400)
        XCTAssertEqual(PhysicalProgressReminderScheduler.horizonDays(for: weekly), 400)
        XCTAssertEqual(PhysicalProgressReminderScheduler.horizonDays(for: monthly), 400)

        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        for preferences in [daily, weekly, monthly] {
            let requests: [PhysicalProgressReminderRequest] = scheduler.requests(preferences: preferences, now: referenceNow)
            XCTAssertEqual(requests.count, PhysicalProgressReminderScheduler.maximumScheduled)
            XCTAssertEqual(requests.first?.identifier, "PHYSICAL_PROGRESS_REMINDER.00")
            XCTAssertEqual(requests.last?.identifier, "PHYSICAL_PROGRESS_REMINDER.11")
        }
    }

    func testTheHorizonNeverExceedsTheHardCeiling() {
        let wide: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true, frequency: .custom, intervalDays: 500
        )

        // 500 se normaliza a 60 y el techo sigue siendo 800 días.
        XCTAssertEqual(wide.intervalDays, 60)
        XCTAssertEqual(PhysicalProgressReminderScheduler.horizonDays(for: wide), 780)
        XCTAssertLessThanOrEqual(
            PhysicalProgressReminderScheduler.horizonDays(for: wide),
            PhysicalProgressReminderScheduler.maximumHorizonDays
        )
    }

    // MARK: - G. Límite y planificación

    func testThePlanNeverExceedsThePendingLimit() {
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: SchedulerRecorder())
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily,
            hour: 20,
            minute: 0
        )

        let requests: [PhysicalProgressReminderRequest] = scheduler.requests(preferences: preferences, now: referenceNow)

        XCTAssertEqual(requests.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertLessThan(requests.count, 64)
        XCTAssertEqual(Set(requests.map(\.identifier)).count, requests.count)
        XCTAssertEqual(requests.first?.identifier, "PHYSICAL_PROGRESS_REMINDER.00")
        XCTAssertEqual(requests.last?.identifier, "PHYSICAL_PROGRESS_REMINDER.11")
    }

    func testSynchronisingTwiceDoesNotDuplicateRequests() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily,
            hour: 20,
            minute: 0
        )

        scheduler.synchronize(preferences: preferences, isAuthorized: true)
        let firstRun: [PhysicalProgressReminderRequest] = recorder.added
        scheduler.synchronize(preferences: preferences, isAuthorized: true)
        let secondRun: [PhysicalProgressReminderRequest] = Array(recorder.added.dropFirst(firstRun.count))

        XCTAssertEqual(firstRun, secondRun)
        XCTAssertEqual(Set(secondRun.map(\.identifier)).count, secondRun.count)
        XCTAssertEqual(recorder.removedPending.count, 2)
        XCTAssertEqual(Set(recorder.removedPending[1]), Set(PhysicalProgressReminderScheduler.identifiers()))
    }

    func testChangingTheTimeReplacesThePreviousPlan() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)

        let evening: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily,
            hour: 20,
            minute: 0
        )
        let morning: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily,
            hour: 7,
            minute: 30
        )

        scheduler.synchronize(preferences: evening, isAuthorized: true)
        let eveningCount: Int = recorder.added.count
        scheduler.synchronize(preferences: morning, isAuthorized: true)
        let added: [PhysicalProgressReminderRequest] = Array(recorder.added.dropFirst(eveningCount))

        // Cada sincronización retira las 12 posiciones antes de programar.
        XCTAssertEqual(recorder.removedPending.first, PhysicalProgressReminderScheduler.identifiers())
        XCTAssertEqual(recorder.removedPending.count, 2)
        XCTAssertEqual(added.count, PhysicalProgressReminderScheduler.maximumScheduled)

        for request in added {
            let components: DateComponents = makeCalendar().dateComponents([.hour, .minute], from: request.fireDate)
            XCTAssertEqual(components.hour, 7)
            XCTAssertEqual(components.minute, 30)
        }
    }

    // MARK: - H. Cancelación

    func testCancellingOnlyRemovesTheReminderIdentifiers() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)

        scheduler.cancelAll()

        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
        XCTAssertFalse(recorder.removedIdentifiers.contains(NotificationManager.restFinishedIdentifier))
        for identifier in recorder.removedIdentifiers {
            XCTAssertTrue(PhysicalProgressReminderScheduler.isReminderIdentifier(identifier))
        }
    }

    func testDisabledPreferencesCancelThePendingPlan() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: false,
            frequency: .daily
        )

        var outcome: PhysicalProgressReminderScheduler.Outcome?
        scheduler.synchronize(preferences: preferences, isAuthorized: true) { result in
            outcome = result
        }

        XCTAssertEqual(outcome, .disabled)
        XCTAssertTrue(recorder.added.isEmpty)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
    }

    func testDeniedPermissionDoesNotSchedule() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily
        )

        var outcome: PhysicalProgressReminderScheduler.Outcome?
        scheduler.synchronize(preferences: preferences, isAuthorized: false) { result in
            outcome = result
        }

        XCTAssertEqual(outcome, .permissionDenied)
        XCTAssertTrue(recorder.added.isEmpty)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
    }

    func testAFailingRegistrationReportsFailure() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        recorder.failAdds = true
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .weekly
        )

        var outcome: PhysicalProgressReminderScheduler.Outcome?
        scheduler.synchronize(preferences: preferences, isAuthorized: true) { result in
            outcome = result
        }

        XCTAssertEqual(outcome, .failed)
        XCTAssertEqual(recorder.added.count, PhysicalProgressReminderScheduler.maximumScheduled)
    }

    func testTheRestNotificationKeepsItsOwnIdentifier() {
        // El recordatorio no comparte identificador ni prefijo con el descanso.
        XCTAssertFalse(PhysicalProgressReminderScheduler.isReminderIdentifier(NotificationManager.restFinishedIdentifier))
        XCTAssertFalse(PhysicalProgressReminderScheduler.isReminderIdentifier("REST_TIMER_END"))
        XCTAssertFalse(PhysicalProgressReminderScheduler.isReminderIdentifier("PHYSICAL_PROGRESS_REMINDER"))
        XCTAssertTrue(PhysicalProgressReminderScheduler.isReminderIdentifier("PHYSICAL_PROGRESS_REMINDER.00"))
    }

    // MARK: - I. Servicio: permisos

    func testEnablingForTheFirstTimeRequestsThePermission() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .notDetermined

        var saved: PhysicalProgressReminderPreferences?
        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { saved = $0 }
        )

        var completed: (PhysicalProgressReminderPreferences, PhysicalProgressReminderOutcome)?
        service.setEnabled(true, preferences: PhysicalProgressReminderPreferences.makeDefault(now: referenceNow, calendar: makeCalendar())) { preferences, outcome in
            completed = (preferences, outcome)
        }

        XCTAssertEqual(authorization.requests, 1)
        XCTAssertEqual(completed?.1, .scheduled(count: PhysicalProgressReminderScheduler.maximumScheduled))
        XCTAssertEqual(saved?.isEnabled, true)
        XCTAssertEqual(recorder.added.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
    }

    func testDeniedPermissionKeepsTheReminderOff() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .denied

        var saved: PhysicalProgressReminderPreferences?
        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { saved = $0 }
        )

        var completed: (PhysicalProgressReminderPreferences, PhysicalProgressReminderOutcome)?
        service.setEnabled(true, preferences: PhysicalProgressReminderPreferences.makeDefault(now: referenceNow, calendar: makeCalendar())) { preferences, outcome in
            completed = (preferences, outcome)
        }

        XCTAssertEqual(completed?.1, .permissionDenied)
        XCTAssertEqual(completed?.0.isEnabled, false)
        XCTAssertEqual(saved?.isEnabled, false)
        XCTAssertEqual(authorization.requests, 0)
        XCTAssertTrue(recorder.added.isEmpty)
    }

    func testAlreadyAuthorizedEnablingDoesNotAskForPermission() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .authorized

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in }
        )

        var outcome: PhysicalProgressReminderOutcome?
        service.setEnabled(true, preferences: PhysicalProgressReminderPreferences.makeDefault(now: referenceNow, calendar: makeCalendar())) { _, result in
            outcome = result
        }

        XCTAssertEqual(authorization.requests, 0)
        XCTAssertEqual(outcome, .scheduled(count: PhysicalProgressReminderScheduler.maximumScheduled))
        XCTAssertEqual(recorder.added.count, PhysicalProgressReminderScheduler.maximumScheduled)
    }

    func testProvisionalPermissionIsEnoughToSchedule() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .provisional

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in }
        )

        var completed: PhysicalProgressReminderOutcome?
        service.setEnabled(true, preferences: PhysicalProgressReminderPreferences.makeDefault(now: referenceNow, calendar: makeCalendar())) { _, outcome in
            completed = outcome
        }

        XCTAssertTrue(PhysicalProgressReminderAuthorization.provisional.canDeliver)
        XCTAssertEqual(completed, .scheduled(count: PhysicalProgressReminderScheduler.maximumScheduled))
        XCTAssertEqual(authorization.requests, 0)
    }

    func testRevokingThePermissionCancelsOnlyTheReminders() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .denied

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in }
        )

        var status: PhysicalProgressReminderAuthorization?
        service.refreshAuthorization { refreshed in
            status = refreshed
        }

        XCTAssertEqual(status, .denied)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
        XCTAssertFalse(recorder.removedIdentifiers.contains(NotificationManager.restFinishedIdentifier))
    }

    // MARK: - J. Servicio: activación y desactivación

    func testDisablingCancelsOnlyTheReminderPlan() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .authorized

        var saved: PhysicalProgressReminderPreferences?
        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { saved = $0 }
        )

        var preferences: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences.makeDefault(now: referenceNow, calendar: makeCalendar())
        preferences.isEnabled = true

        var completed: PhysicalProgressReminderOutcome?
        service.setEnabled(false, preferences: preferences) { updated, outcome in
            completed = outcome
            XCTAssertFalse(updated.isEnabled)
        }

        XCTAssertEqual(completed, .disabled)
        XCTAssertEqual(saved?.isEnabled, false)
        XCTAssertTrue(recorder.added.isEmpty)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
    }

    func testRepeatedActivationAndDeactivationKeepsOnePlan() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .authorized

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in }
        )

        let base: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences.makeDefault(now: referenceNow, calendar: makeCalendar())

        service.setEnabled(true, preferences: base)
        service.setEnabled(false, preferences: base)
        service.setEnabled(true, preferences: base)

        // Dos activaciones y una desactivación: tres limpiezas y dos planes.
        XCTAssertEqual(recorder.removedPending.count, 3)
        XCTAssertEqual(recorder.added.count, 2 * PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(Set(recorder.added.map(\.identifier)).count, PhysicalProgressReminderScheduler.maximumScheduled)
    }

    func testChangingTheIntervalReprogrammesWithoutDuplicates() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .authorized

        var saved: PhysicalProgressReminderPreferences?
        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { saved = $0 }
        )

        let custom: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .custom,
            hour: 20,
            minute: 0,
            intervalDays: 5,
            anchor: date(2026, 12, 10)
        )

        var outcome: PhysicalProgressReminderOutcome?
        service.apply(custom) { updated, result in
            outcome = result
            XCTAssertEqual(updated.intervalDays, 5)
        }

        XCTAssertEqual(outcome, .scheduled(count: PhysicalProgressReminderScheduler.maximumScheduled))
        XCTAssertEqual(saved?.intervalDays, 5)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
        XCTAssertEqual(recorder.added.count, PhysicalProgressReminderScheduler.maximumScheduled)

        let days: [Double] = recorder.added.map { request in
            request.fireDate.timeIntervalSince(date(2026, 12, 10, 20, 0))
        }
        XCTAssertEqual(days[0], 0.0, accuracy: 1.0)
        XCTAssertEqual(days[1], 5.0 * 24 * 60 * 60, accuracy: 1.0)
    }

    func testApplyingPrefsWithoutPermissionDoesNotSchedule() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .denied

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in }
        )

        var outcome: PhysicalProgressReminderOutcome?
        service.apply(PhysicalProgressReminderPreferences(isEnabled: true, frequency: .daily)) { _, result in
            outcome = result
        }

        XCTAssertEqual(outcome, .permissionDenied)
        XCTAssertTrue(recorder.added.isEmpty)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
    }

    func testLaunchSynchronisationDoesNothingWhenTheReminderIsOff() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .authorized

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in }
        )
        service.synchronizeOnLaunch()

        // Desactivado: no programa y ni siquiera consulta el permiso.
        XCTAssertTrue(recorder.added.isEmpty)
        XCTAssertEqual(authorization.statusReads, 0)
    }

    func testLaunchSynchronisationRestoresTheWindowWhenActive() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .authorized

        let active: PhysicalProgressReminderPreferences = PhysicalProgressReminderPreferences(
            isEnabled: true,
            frequency: .daily,
            hour: 20,
            minute: 0,
            anchor: date(2026, 12, 10)
        )

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in },
            loaded: { active }
        )
        service.synchronizeOnLaunch()

        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
        XCTAssertEqual(recorder.added.count, PhysicalProgressReminderScheduler.maximumScheduled)
        XCTAssertEqual(Set(recorder.added.map(\.identifier)).count, PhysicalProgressReminderScheduler.maximumScheduled)
    }

    func testLaunchSynchronisationCancelsWhenThePermissionWasRevoked() {
        let recorder: SchedulerRecorder = SchedulerRecorder()
        let scheduler: PhysicalProgressReminderScheduler = makeScheduler(recorder: recorder)
        let authorization: AuthorizationStub = AuthorizationStub()
        authorization.status = .denied

        let service: PhysicalProgressReminderService = makeService(
            scheduler: scheduler,
            authorization: authorization,
            saved: { _ in },
            loaded: { PhysicalProgressReminderPreferences(isEnabled: true, frequency: .daily) }
        )
        service.synchronizeOnLaunch()

        XCTAssertTrue(recorder.added.isEmpty)
        XCTAssertEqual(recorder.removedIdentifiers, PhysicalProgressReminderScheduler.identifiers())
        XCTAssertFalse(recorder.removedIdentifiers.contains(NotificationManager.restFinishedIdentifier))
    }

    // MARK: - K. Delegado y navegación

    func testTheReminderIsShownWhenTheAppIsOpen() {
        let reminder: UNNotificationPresentationOptions = AppNotificationPresentation.options(
            forIdentifier: "PHYSICAL_PROGRESS_REMINDER.00"
        )

        XCTAssertTrue(reminder.contains(.banner))
        XCTAssertTrue(reminder.contains(.list))
        XCTAssertTrue(reminder.contains(.sound))
    }

    func testTheRestNotificationKeepsItsForegroundBehaviour() {
        let rest: UNNotificationPresentationOptions = AppNotificationPresentation.options(
            forIdentifier: NotificationManager.restFinishedIdentifier
        )

        XCTAssertTrue(rest.isEmpty)
    }

    func testOnlyTheReminderOpensPhysicalProgress() {
        XCTAssertTrue(AppNotificationPresentation.opensPhysicalProgress(forIdentifier: "PHYSICAL_PROGRESS_REMINDER.03"))
        XCTAssertFalse(AppNotificationPresentation.opensPhysicalProgress(forIdentifier: NotificationManager.restFinishedIdentifier))
        XCTAssertFalse(AppNotificationPresentation.opensPhysicalProgress(forIdentifier: "OTHER_NOTIFICATION"))
    }

    func testTheRouterCountsEveryTap() {
        let router: PhysicalProgressReminderRouter = PhysicalProgressReminderRouter()
        XCTAssertEqual(router.openRequestCount, 0)

        router.requestOpen()
        XCTAssertEqual(router.openRequestCount, 1)

        router.requestOpen()
        XCTAssertEqual(router.openRequestCount, 2)
    }
}
