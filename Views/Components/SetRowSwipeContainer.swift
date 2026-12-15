import SwiftUI

/// Contenedor de una fila de serie con la acción de eliminación por
/// deslizamiento lateral.
///
/// Reproduce el patrón estable de `RoutineRowView`:
///
/// 1. El gesto se mide en un espacio de coordenadas **con nombre único por
///    fila**, que pertenece al contenedor y no a la superficie que se mueve.
/// 2. El gesto vive en una banda fija (número de serie y zona GHOST) que no
///    lleva `.offset`, así que su traslación nunca se realimenta.
/// 3. Solo la superficie visual se desplaza con `.offset`.
/// 4. La acción roja está en una capa `.background` de ancho constante: no
///    propone tamaño, no recompone la fila y no altera su layout.
///
/// Los campos de peso/repeticiones y el botón de check quedan fuera de la
/// banda del gesto y mantienen su comportamiento habitual.
struct SetRowSwipeContainer<Content: View>: View {
    /// Identidad de la serie. Da nombre al espacio de coordenadas y nunca se
    /// sustituye por la posición de la fila.
    let setID: UUID
    /// Serie cuya acción está abierta ahora mismo. Solo puede haber una.
    @Binding var openSetRowID: UUID?
    /// `false` cuando la serie es la única del ejercicio: no se puede eliminar.
    let canRemove: Bool
    /// Se invoca al pulsar la acción revelada. Elimina la serie en el acto: no
    /// hay confirmación intermedia.
    let onRequestRemove: () -> Void
    /// Fila original (`SetRowView` o `TimeSetRowView`).
    private let content: () -> Content

    @State private var dragOffset: CGFloat = 0.0
    @State private var thresholdHapticTriggered = false

    /// Ancho fijo de la acción. Constante para que el arrastre no recomponga
    /// nada y para que el texto `ELIMINAR` nunca se recorte.
    private static var actionWidth: CGFloat { 88.0 }
    /// Recorrido mínimo para que la acción quede abierta.
    private static var openThreshold: CGFloat { 44.0 }
    /// Recorrido hacia el lado contrario que cierra una acción abierta.
    private static var closeThreshold: CGFloat { 24.0 }

    init(
        setID: UUID,
        openSetRowID: Binding<UUID?>,
        canRemove: Bool,
        onRequestRemove: @escaping () -> Void,
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.setID = setID
        self._openSetRowID = openSetRowID
        self.canRemove = canRemove
        self.onRequestRemove = onRequestRemove
        self.content = content
    }

    private var coordinateSpaceName: String {
        return "appgym.set.row.\(setID.uuidString)"
    }

    private var isOpen: Bool {
        return openSetRowID == setID
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            if canRemove {
                deleteAction
            }

            rowSurface
                .offset(x: dragOffset)
        }
        .frame(maxWidth: .infinity)
        .coordinateSpace(.named(coordinateSpaceName))
        .clipShape(Rectangle())
        .overlay(alignment: .leading) {
            gestureBand
        }
        .onAppear {
            syncOffsetWithOpenState()
        }
        .onChange(of: openSetRowID) { _, _ in
            syncOffsetWithOpenState()
        }
    }

    // MARK: Superficie visual

    /// La fila ocupa siempre el ancho completo del contenedor, así que al
    /// desplazarla no se recorta su contenido. El fondo es opaco para que la
    /// acción roja no se transparente a través de los textos y los campos.
    private var rowSurface: some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(EndfieldPalette.bgPanel)
    }

    private var deleteAction: some View {
        Button(action: requestRemoval) {
            HStack(spacing: 6.0) {
                Image(systemName: "trash.fill")
                    .font(EndfieldFont.mono(10.0, weight: .bold))

                Text("ELIMINAR")
                    .font(EndfieldFont.mono(10.0, weight: .heavy))
                    .tracking(1.0)
                    .lineLimit(1)
                    .fixedSize()
            }
            .foregroundStyle(EndfieldPalette.bgPrimary)
            .frame(width: Self.actionWidth)
            .frame(maxHeight: .infinity)
            .background(EndfieldPalette.accentRed)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Eliminar la serie")
        .accessibilityHint("Elimina la serie inmediatamente, sin confirmación.")
    }

    // MARK: Zona sensible

    /// Banda estable del gesto: número de serie y zona GHOST, el 40 % del ancho
    /// de la fila. No contiene ningún `TextField` ni botón, y no se desplaza
    /// con la fila.
    private var gestureBand: some View {
        GeometryReader { geometry in
            Color.clear
                .frame(width: geometry.size.width * 0.4, height: geometry.size.height)
                .contentShape(Rectangle())
                // `.simultaneousGesture` y no `.gesture`: así el arrastre del
                // `ScrollView` sigue siendo independiente y un gesto vertical que
                // empiece en esta banda desplaza la lista. La acción solo se
                // abre si el recorrido horizontal supera el umbral, porque
                // `onChanged` descarta la dirección vertical y devuelve la fila
                // a su sitio. Es el mismo modificador que usa `RoutineRowView`.
                .simultaneousGesture(swipeGesture, including: canRemove ? .all : .none)
        }
    }

    private var swipeGesture: some Gesture {
        DragGesture(minimumDistance: 12.0, coordinateSpace: .named(coordinateSpaceName))
            .onChanged { value in
                guard canRemove else { return }

                guard abs(value.translation.width) > abs(value.translation.height) else {
                    // El dedo ha tomado una dirección vertical: la fila vuelve
                    // a su sitio y el scroll conserva el gesto.
                    if dragOffset != 0.0 {
                        resetSwipe()
                    }
                    return
                }

                let base: CGFloat = isOpen ? -Self.actionWidth : 0.0
                let proposed: CGFloat = base + value.translation.width
                dragOffset = min(0.0, max(-Self.actionWidth, proposed))

                if abs(dragOffset) >= Self.openThreshold, !thresholdHapticTriggered {
                    thresholdHapticTriggered = true
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
            }
            .onEnded { value in
                guard canRemove else { return }
                thresholdHapticTriggered = false

                guard abs(value.translation.width) > abs(value.translation.height) else {
                    syncOffsetWithOpenState()
                    return
                }

                // Deslizar hacia el lado contrario cierra sin esperar al umbral.
                if isOpen && value.translation.width >= Self.closeThreshold {
                    closeRow()
                    return
                }

                if abs(dragOffset) >= Self.openThreshold {
                    openRow()
                } else {
                    closeRow()
                }
            }
    }

    // MARK: Estado del desplazamiento

    private func requestRemoval() {
        closeRow()
        onRequestRemove()
    }

    private func openRow() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            dragOffset = -Self.actionWidth
        }
        if openSetRowID != setID {
            openSetRowID = setID
        }
    }

    private func closeRow() {
        thresholdHapticTriggered = false

        if dragOffset != 0.0 {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
                dragOffset = 0.0
            }
        }

        if openSetRowID == setID {
            openSetRowID = nil
        }
    }

    private func resetSwipe() {
        thresholdHapticTriggered = false

        withAnimation(.spring(response: 0.3, dampingFraction: 0.82)) {
            dragOffset = isOpen ? -Self.actionWidth : 0.0
        }
    }

    /// Mantiene el desplazamiento visual coherente con la fila abierta: al
    /// abrir otra fila, esta vuelve sola a su posición.
    private func syncOffsetWithOpenState() {
        thresholdHapticTriggered = false
        let target: CGFloat = isOpen ? -Self.actionWidth : 0.0
        guard dragOffset != target else { return }

        withAnimation(.spring(response: 0.26, dampingFraction: 0.86)) {
            dragOffset = target
        }
    }
}
