import SwiftUI

// MARK: - Componentes compartidos de la ficha de ejercicio

/// Fila de menú con el mismo aspecto técnico que la ficha de edición.
/// Muestra el código del apartado, el título y el valor actual; al tocarla
/// abre un menú con las opciones.
struct ExerciseMenuRow<MenuContent: View>: View {
    let code: String
    let title: String
    let currentValue: String
    @ViewBuilder let menuContent: () -> MenuContent

    var body: some View {
        HStack(spacing: 8.0) {
            VStack(alignment: .leading, spacing: 2.0) {
                Text(code)
                    .font(EndfieldFont.label(8.0))
                    .tracking(1.2)
                    .foregroundStyle(EndfieldPalette.textSecondary)

                Text(title)
                    .font(EndfieldFont.mono(11.0, weight: .semibold))
                    .foregroundStyle(EndfieldPalette.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            Spacer(minLength: 6.0)

            Menu {
                menuContent()
            } label: {
                HStack(spacing: 4.0) {
                    Text(currentValue.uppercased())
                        .font(EndfieldFont.label(9.0))
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(EndfieldFont.mono(8.0, weight: .bold))
                }
                .foregroundStyle(EndfieldPalette.accentYellow)
                .padding(.horizontal, 8.0)
                .padding(.vertical, 5.0)
                .background(EndfieldPalette.bgElevated)
                .clipShape(ChamferedRectangle(cut: 3.0))
                .overlay {
                    ChamferedRectangle(cut: 3.0)
                        .stroke(EndfieldPalette.borderSubtle, lineWidth: 1.0)
                }
            }
            .accessibilityLabel(title)
            .accessibilityValue(currentValue)
        }
        .padding(.horizontal, 9.0)
        .padding(.vertical, 7.0)
        .background(EndfieldPalette.bgElevated)
        .clipShape(ChamferedRectangle(cut: EndfieldMetrics.tightCut * 0.8))
        .overlay {
            ChamferedRectangle(cut: EndfieldMetrics.tightCut * 0.8)
                .stroke(EndfieldPalette.borderSubtle, lineWidth: 1.0)
        }
    }
}

/// Botón de selección en fila (complejo o aislamiento, por ejemplo).
struct ExerciseSegmentButton: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(EndfieldFont.label(9.0))
                .tracking(1.0)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isSelected ? EndfieldPalette.bgPrimary : EndfieldPalette.textSecondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8.0)
                .background(isSelected ? EndfieldPalette.accentYellow : EndfieldPalette.bgElevated)
                .clipShape(ChamferedRectangle(cut: 4.0))
                .overlay {
                    ChamferedRectangle(cut: 4.0)
                        .stroke(
                            isSelected ? EndfieldPalette.accentYellow : EndfieldPalette.borderSubtle,
                            lineWidth: 1.0
                        )
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? AccessibilityTraits.isSelected : AccessibilityTraits())
    }
}

/// Botón «GENERAR NOMBRE» debajo del campo de nombre. La confirmación la decide
/// la pantalla que lo usa.
struct GenerateNameButton: View {
    let action: () -> Void

    var body: some View {
        HStack {
            Spacer(minLength: 0.0)
            Button(action: action) {
                HStack(spacing: 6.0) {
                    Image(systemName: "wand.and.stars")
                        .font(EndfieldFont.mono(9.0, weight: .bold))
                    Text("GENERAR NOMBRE")
                        .font(EndfieldFont.label(9.0))
                        .tracking(1.0)
                }
                .foregroundStyle(EndfieldPalette.accentYellow)
                .padding(.horizontal, 10.0)
                .padding(.vertical, 6.0)
                .background(EndfieldPalette.bgElevated)
                .clipShape(ChamferedRectangle(cut: 3.0))
                .overlay {
                    ChamferedRectangle(cut: 3.0)
                        .stroke(EndfieldPalette.accentYellow.opacity(0.5), lineWidth: 1.0)
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Generar nombre")
        }
    }
}
