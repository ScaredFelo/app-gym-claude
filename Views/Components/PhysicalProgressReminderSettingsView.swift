import SwiftUI

// MARK: - Ajuste del recordatorio de Evolución Física

/// Configuración del recordatorio de Evolución Física dentro de Ajustes.
///
/// Solo presenta y edita el valor: pedir permiso, guardar y reprogramar es
/// responsabilidad de `PhysicalProgressReminderService`. La vista no escribe en
/// el centro de notificaciones ni en `UserDefaults`.
struct PhysicalProgressReminderSettingsView: View {
    @Binding var preferences: PhysicalProgressReminderPreferences
    let authorization: PhysicalProgressReminderAuthorization
    let isUpdating: Bool
    let onEnabledChanged: (Bool) -> Void
    let onPreferencesChanged: (PhysicalProgressReminderPreferences) -> Void
    let onOpenSystemSettings: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12.0) {
            TacticalToggleRow(
                code: "EFR",
                title: "Recordatorio de Evolución Física",
                isOn: enabledBinding
            )
            .disabled(isUpdating)

            Text("Recibe un aviso para registrar tus fotografías de progreso. El aviso solo abre Evolución Física: no hace fotos ni guarda nada.")
                .font(EndfieldFont.mono(9.0))
                .foregroundStyle(EndfieldPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if preferences.isEnabled {
                Rectangle()
                    .fill(EndfieldPalette.borderSubtle)
                    .frame(height: 1.0)

                frequencyBlock

                switch preferences.frequency {
                case .weekly:
                    weekdayBlock
                case .monthly:
                    dayOfMonthBlock
                case .custom:
                    intervalBlock
                case .daily:
                    EmptyView()
                }

                Rectangle()
                    .fill(EndfieldPalette.borderSubtle)
                    .frame(height: 1.0)

                timeBlock

                Text(preferences.scheduleDescription.uppercased())
                    .font(EndfieldFont.label(9.0))
                    .tracking(0.8)
                    .foregroundStyle(EndfieldPalette.accentCyan)
                    .fixedSize(horizontal: false, vertical: true)
            }

            permissionBlock
        }
    }

    // MARK: - Interruptor

    private var enabledBinding: Binding<Bool> {
        return Binding(
            get: { preferences.isEnabled },
            set: { (isEnabled: Bool) in
                // El servicio decide si el recordatorio puede quedar activo: si
                // el permiso está denegado, vuelve a `false`.
                onEnabledChanged(isEnabled)
            }
        )
    }

    // MARK: - Frecuencia

    private var frequencyBlock: some View {
        VStack(alignment: .leading, spacing: 7.0) {
            Text("FRECUENCIA")
                .font(EndfieldFont.label(8.0))
                .tracking(1.0)
                .foregroundStyle(EndfieldPalette.textSecondary)

            HStack(spacing: 6.0) {
                ForEach(PhysicalProgressReminderFrequency.allCases) { (frequency: PhysicalProgressReminderFrequency) in
                    frequencyChip(frequency)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func frequencyChip(_ frequency: PhysicalProgressReminderFrequency) -> some View {
        let isSelected: Bool = preferences.frequency == frequency

        return Button {
            guard preferences.frequency != frequency else { return }
            preferences.frequency = frequency
            onPreferencesChanged(preferences)
        } label: {
            Text(frequency.title)
                .font(EndfieldFont.label(8.0))
                .tracking(0.6)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(isSelected ? EndfieldPalette.bgPrimary : EndfieldPalette.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8.0)
                .padding(.horizontal, 4.0)
                .background(isSelected ? EndfieldPalette.accentYellow : EndfieldPalette.bgElevated)
                .clipShape(ChamferedRectangle(cut: EndfieldMetrics.cellCut))
                .overlay {
                    ChamferedRectangle(cut: EndfieldMetrics.cellCut)
                        .stroke(
                            isSelected ? EndfieldPalette.accentYellow : EndfieldPalette.borderSubtle,
                            lineWidth: 1.0
                        )
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(isUpdating)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // MARK: - Día de la semana

    private var weekdayBlock: some View {
        HStack(spacing: 8.0) {
            Text("DÍA DE LA SEMANA")
                .font(EndfieldFont.label(8.0))
                .tracking(1.0)
                .foregroundStyle(EndfieldPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 4.0)

            Picker(
                "Día de la semana",
                selection: Binding(
                    get: { preferences.weekday },
                    set: { (weekday: Int) in
                        preferences.weekday = weekday
                        onPreferencesChanged(preferences)
                    }
                )
            ) {
                ForEach(1...7, id: \.self) { (weekday: Int) in
                    Text(PhysicalProgressReminderPreferences.weekdayNames[weekday - 1])
                        .tag(weekday)
                }
            }
            .pickerStyle(.menu)
            .tint(EndfieldPalette.accentYellow)
            .disabled(isUpdating)
            .accessibilityLabel("Día de la semana del recordatorio")
        }
    }

    // MARK: - Día del mes

    private var dayOfMonthBlock: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            HStack(spacing: 8.0) {
                Text("DÍA DEL MES")
                    .font(EndfieldFont.label(8.0))
                    .tracking(1.0)
                    .foregroundStyle(EndfieldPalette.textSecondary)

                Spacer(minLength: 4.0)

                Text("\(preferences.dayOfMonth)")
                    .font(EndfieldFont.mono(12.0, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(EndfieldPalette.accentYellow)
            }

            Stepper(
                value: Binding(
                    get: { preferences.dayOfMonth },
                    set: { (day: Int) in
                        preferences.dayOfMonth = day
                        onPreferencesChanged(preferences)
                    }
                ),
                in: PhysicalProgressReminderPreferences.dayOfMonthRange
            ) {
                Text("Ajustar día del mes: \(preferences.dayOfMonth)")
                    .font(EndfieldFont.mono(9.0))
                    .foregroundStyle(EndfieldPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .tint(EndfieldPalette.accentYellow)
            .disabled(isUpdating)

            Text("Si el mes es más corto, el aviso llega el último día de ese mes.")
                .font(EndfieldFont.mono(9.0))
                .foregroundStyle(EndfieldPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Intervalo personalizado

    private var intervalBlock: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            HStack(spacing: 8.0) {
                Text("CADA CUÁNTOS DÍAS")
                    .font(EndfieldFont.label(8.0))
                    .tracking(1.0)
                    .foregroundStyle(EndfieldPalette.textSecondary)

                Spacer(minLength: 4.0)

                Text("\(preferences.intervalDays) DÍAS")
                    .font(EndfieldFont.mono(12.0, weight: .bold))
                    .monospacedDigit()
                    .foregroundStyle(EndfieldPalette.accentYellow)
            }

            Stepper(
                value: Binding(
                    get: { preferences.intervalDays },
                    set: { (days: Int) in
                        preferences.intervalDays = days
                        onPreferencesChanged(preferences)
                    }
                ),
                in: PhysicalProgressReminderPreferences.intervalRange
            ) {
                Text("Ajustar intervalo: \(preferences.intervalDays) días")
                    .font(EndfieldFont.mono(9.0))
                    .foregroundStyle(EndfieldPalette.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .tint(EndfieldPalette.accentYellow)
            .disabled(isUpdating)

            Text("Entre \(PhysicalProgressReminderPreferences.intervalRange.lowerBound) y \(PhysicalProgressReminderPreferences.intervalRange.upperBound) días.")
                .font(EndfieldFont.mono(9.0))
                .foregroundStyle(EndfieldPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Hora

    private var timeBlock: some View {
        HStack(spacing: 8.0) {
            Text("HORA DEL RECORDATORIO")
                .font(EndfieldFont.label(8.0))
                .tracking(1.0)
                .foregroundStyle(EndfieldPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            Spacer(minLength: 4.0)

            DatePicker(
                "Hora del recordatorio",
                selection: timeBinding,
                displayedComponents: .hourAndMinute
            )
            .labelsHidden()
            .datePickerStyle(.compact)
            .tint(EndfieldPalette.accentYellow)
            .disabled(isUpdating)
        }
    }

    private var timeBinding: Binding<Date> {
        return Binding(
            get: {
                var components: DateComponents = DateComponents()
                components.hour = preferences.hour
                components.minute = preferences.minute
                return Calendar.current.date(from: components) ?? Date()
            },
            set: { (date: Date) in
                let components: DateComponents = Calendar.current.dateComponents([.hour, .minute], from: date)
                preferences.hour = components.hour ?? preferences.hour
                preferences.minute = components.minute ?? preferences.minute
                onPreferencesChanged(preferences)
            }
        )
    }

    // MARK: - Permiso

    @ViewBuilder
    private var permissionBlock: some View {
        if authorization == .denied {
            VStack(alignment: .leading, spacing: 7.0) {
                Text("Las notificaciones de AppGym están desactivadas. El recordatorio no se entregará hasta que las actives en Ajustes de iOS.")
                    .font(EndfieldFont.mono(9.0))
                    .foregroundStyle(EndfieldPalette.accentRed)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    onOpenSystemSettings()
                } label: {
                    HStack(spacing: 7.0) {
                        Image(systemName: "gearshape")
                            .font(EndfieldFont.mono(11.0, weight: .bold))

                        Text("ABRIR AJUSTES DE iOS")
                            .font(EndfieldFont.mono(11.0, weight: .bold))
                            .tracking(1.0)
                    }
                }
                .buttonStyle(EndfieldSecondaryButtonStyle(tint: EndfieldPalette.accentRed))
            }
        } else if preferences.isEnabled {
            HStack(spacing: 6.0) {
                Image(systemName: authorization.canDeliver ? "checkmark.circle" : "exclamationmark.circle")
                    .font(EndfieldFont.mono(9.0, weight: .bold))

                Text(authorization.statusText.uppercased())
                    .font(EndfieldFont.label(8.0))
                    .tracking(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(authorization.canDeliver ? EndfieldPalette.accentCyan : EndfieldPalette.accentYellow)
        }
    }
}
