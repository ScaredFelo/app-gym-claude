import SwiftUI
import SwiftData

// MARK: - Paleta de la gráfica

/// Cada color que la gráfica de volumen puede dibujar en un segmento.
///
/// Es la única fuente de verdad del color: la fila y la leyenda lo piden a
/// `WeeklyMuscleVolumePalette`, así que no pueden desincronizarse.
/// El cardio no tiene color propio: sus minutos viajan en el amarillo de las
/// series objetivo y se distinguen por la unidad (` min`) y por la nota de la
/// leyenda.
enum WeeklyMuscleVolumeSegment: String, CaseIterable, Identifiable {
    case primary
    case secondary
    case lateralDeltoid
    case posteriorDeltoid
    case shoulderSecondary
    case brachialis

    var id: String { rawValue }
}

enum WeeklyMuscleVolumePalette {
    /// Amarillo táctico: series objetivo de cualquier músculo, incluida la
    /// porción anterior del deltoides.
    static let primary: Color = EndfieldPalette.accentYellow
    /// Azul de las series secundarias de cualquier músculo salvo el hombro.
    static let secondary: Color = Color(red: 77.0 / 255.0, green: 141.0 / 255.0, blue: 255.0 / 255.0)
    /// Azul más claro de la porción lateral del deltoides. La hace legible
    /// sobre el fondo oscuro y la separa del azul secundario.
    static let lateralDeltoid: Color = Color(red: 64.0 / 255.0, green: 170.0 / 255.0, blue: 255.0 / 255.0)
    /// Morado de la porción posterior del deltoides.
    static let posteriorDeltoid: Color = Color(red: 176.0 / 255.0, green: 120.0 / 255.0, blue: 255.0 / 255.0)
    /// Gris del trabajo general del hombro cuando participa como secundario.
    static let shoulderSecondary: Color = Color(white: 0.62)
    /// Verde azulado del braquial, complemento de la fila de bíceps. Se separa
    /// del amarillo de bíceps y de los azules de secundarias.
    static let brachialis: Color = Color(red: 80.0 / 255.0, green: 220.0 / 255.0, blue: 160.0 / 255.0)

    /// Nota que separa las dos magnitudes de la gráfica.
    static let cardioNote: String = "La fila de cardio se mide en minutos (150 min de referencia), no en series."

    static func color(for segment: WeeklyMuscleVolumeSegment) -> Color {
        switch segment {
        case .primary: return primary
        case .secondary: return secondary
        case .lateralDeltoid: return lateralDeltoid
        case .posteriorDeltoid: return posteriorDeltoid
        case .shoulderSecondary: return shoulderSecondary
        case .brachialis: return brachialis
        }
    }

    /// Color real de una categoría de la fila. El papel manda: una categoría
    /// secundaria del hombro es gris, y la principal de una porción del
    /// deltoides tiene su propio azul o morado.
    static func segment(for category: WeeklyMuscleVolumeItemCategory) -> WeeklyMuscleVolumeSegment {
        if category.role == .secondary {
            return category.muscle.isShoulder ? .shoulderSecondary : .secondary
        }

        switch category.muscle {
        case .deltoidLateral:
            return .lateralDeltoid
        case .deltoidPosterior:
            return .posteriorDeltoid
        case .brachialis:
            return .brachialis
        default:
            return .primary
        }
    }

    static func color(for category: WeeklyMuscleVolumeItemCategory) -> Color {
        return color(for: segment(for: category))
    }

    /// Entradas de la leyenda. Son constantes: no dependen de la semana ni de
    /// los músculos que tengan volumen.
    static let legend: [WeeklyMuscleVolumeLegendEntry] = [
        WeeklyMuscleVolumeLegendEntry(segment: .primary, title: "Series objetivo"),
        WeeklyMuscleVolumeLegendEntry(segment: .secondary, title: "Secundarias"),
        WeeklyMuscleVolumeLegendEntry(segment: .lateralDeltoid, title: "Deltoides lateral"),
        WeeklyMuscleVolumeLegendEntry(segment: .posteriorDeltoid, title: "Deltoides posterior"),
        WeeklyMuscleVolumeLegendEntry(segment: .shoulderSecondary, title: "Hombro secundario"),
        WeeklyMuscleVolumeLegendEntry(segment: .brachialis, title: "Braquial (en bíceps)")
    ]
}

/// Una entrada de la leyenda: el segmento que explica y su rótulo.
struct WeeklyMuscleVolumeLegendEntry: Identifiable, Equatable {
    let segment: WeeklyMuscleVolumeSegment
    let title: String

    var id: String { segment.rawValue }

    /// El color se pide a la paleta, nunca se guarda por separado.
    var color: Color {
        return WeeklyMuscleVolumePalette.color(for: segment)
    }
}

// MARK: - Gráfica horizontal de volumen semanal

/// Barras horizontales de series completadas por grupo muscular en los
/// últimos 7 días. Cada barra se divide en segmentos medidos con la misma
/// escala: amarillo para las series objetivo y azul para las secundarias.
///
/// El hombro es un único músculo con tres porciones, así que ocupa **una sola
/// fila** con cuatro categorías: deltoides anterior, lateral, posterior y el
/// trabajo general del hombro (secundario).
/// Mantiene la estética táctica: barras finas, esquinas biseladas y contador
/// monospaciado.
struct WeeklyMuscleVolumeBarChart: View {

    /// Sesiones ya cargadas por la vista de Progreso.
    let sessions: [WorkoutSession]
    /// Final de la ventana móvil de siete días. Es la misma referencia que usa
    /// el mapa corporal, así que las dos representaciones no pueden discrepar.
    let referenceDate: Date
    /// Marcas de procedencia persistidas. La gráfica tiene que respetar la
    /// clasificación efectiva: un secundario que el usuario eliminó a mano no
    /// puede seguir sumando volumen.
    ///
    /// `@Query` no expone el error de su lectura, así que la pantalla las carga
    /// con `ModelContext.fetch` (que lanza) en una sola consulta y las pasa a
    /// este componente: un fallo no puede leerse como «sin personalización».
    let provenance: MuscleProvenanceSnapshot

    private static let labelWidth: CGFloat = 118.0
    private static let barHeight: CGFloat = 22.0
    private static let barSpacing: CGFloat = 4.0
    /// Referencia semanal de cardio aerobio. La barra de cardio se mide contra
    /// este valor fijo (y no contra su propio total) para que cada sesión
    /// alargue la barra en lugar de quedar siempre llena.
    private static let cardioReferenceMinutes: Int = 150

    var body: some View {
        VStack(alignment: .leading, spacing: 8.0) {
            Text("VOLUMEN SEMANAL // SERIES Y MINUTOS DE CARDIO")
                .font(EndfieldFont.label(9.0, weight: .bold))
                .tracking(1.0)
                .foregroundStyle(EndfieldPalette.accentYellow)
                .lineLimit(1)
                .minimumScaleFactor(0.55)

            if let items: [WeeklyMuscleVolumeItem] = computeItems() {
                VStack(spacing: Self.barSpacing) {
                    ForEach(items) { (item: WeeklyMuscleVolumeItem) in
                        WeeklyMuscleVolumeRow(
                            item: item,
                            labelWidth: Self.labelWidth,
                            barHeight: Self.barHeight
                        )
                    }
                }
            } else {
                // Sin procedencia legible no se pinta volumen: contar los
                // músculos inferidos devolvería los que el usuario quitó.
                Text("VOLUMEN NO DISPONIBLE")
                    .font(EndfieldFont.mono(9.0, weight: .semibold))
                    .foregroundStyle(EndfieldPalette.accentRed)

                Text("No se pudo leer la personalización muscular, así que no se ha calculado el volumen para no contar músculos que quitaste a mano.")
                    .font(EndfieldFont.label(8.0))
                    .foregroundStyle(EndfieldPalette.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // La leyenda explica los colores reales y no depende de los datos
            // de la semana: aparece también con todas las barras a cero.
            WeeklyMuscleVolumeLegend()
        }
    }

    // MARK: Cálculo

    /// Compone una fila por grupo muscular y otra para los minutos de cardio.
    /// El hombro aparece una sola vez con sus cuatro categorías. Devuelve
    /// siempre todos los grupos, incluidos los que van a 0.
    private func computeItems() -> [WeeklyMuscleVolumeItem]? {
        // La procedencia es obligatoria en el cálculo: sin una lectura correcta
        // no hay volumen, en lugar de un volumen calculado como si no hubiera
        // personalizaciones.
        guard let provenanceMap: [UUID: MuscleClassificationProvenance] = provenance.map else {
            return nil
        }
        let summary: WeeklyMuscleVolumeSummary = WeeklyMuscleVolumeService.summary(
            sessions: sessions,
            provenance: provenanceMap,
            referenceDate: referenceDate
        )
        // Las series comparten una única escala; el cardio mantiene la suya en
        // minutos y no se mezcla con los contadores musculares.
        let minutesScale: Int = max(Self.cardioReferenceMinutes, summary.cardioMinutes)

        return MuscleGroup.progressRows.map { (group: MuscleGroup) -> WeeklyMuscleVolumeItem in
            if group == .cardio {
                return WeeklyMuscleVolumeItem(
                    group: group,
                    categories: [
                        WeeklyMuscleVolumeItemCategory(muscle: .cardio, role: .primary, value: summary.cardioMinutes)
                    ],
                    unitSuffix: " min",
                    scale: minutesScale
                )
            }

            if group == .shoulder {
                let shoulder: ShoulderDeltoidVolume = summary.shoulderVolume
                return WeeklyMuscleVolumeItem(
                    group: group,
                    categories: [
                        WeeklyMuscleVolumeItemCategory(
                            muscle: .deltoidAnterior,
                            role: .primary,
                            value: shoulder.anteriorSets
                        ),
                        WeeklyMuscleVolumeItemCategory(
                            muscle: .deltoidLateral,
                            role: .primary,
                            value: shoulder.lateralSets
                        ),
                        WeeklyMuscleVolumeItemCategory(
                            muscle: .deltoidPosterior,
                            role: .primary,
                            value: shoulder.posteriorSets
                        ),
                        WeeklyMuscleVolumeItemCategory(
                            muscle: .shoulder,
                            role: .secondary,
                            value: shoulder.secondarySets
                        )
                    ],
                    unitSuffix: "",
                    scale: summary.maxTotalSets
                )
            }

            if group == .biceps {
                // El braquial cuenta como bíceps: su volumen va como segmento de
                // otro color dentro de la misma fila.
                let biceps: MuscleSetVolume = summary.volume(for: .biceps)
                let brachialis: MuscleSetVolume = summary.volume(for: .brachialis)
                return WeeklyMuscleVolumeItem(
                    group: group,
                    categories: [
                        WeeklyMuscleVolumeItemCategory(muscle: .biceps, role: .primary, value: biceps.primarySets),
                        WeeklyMuscleVolumeItemCategory(muscle: .biceps, role: .secondary, value: biceps.secondarySets),
                        WeeklyMuscleVolumeItemCategory(muscle: .brachialis, role: .primary, value: brachialis.primarySets),
                        WeeklyMuscleVolumeItemCategory(muscle: .brachialis, role: .secondary, value: brachialis.secondarySets)
                    ],
                    unitSuffix: "",
                    scale: summary.maxTotalSets
                )
            }

            let volume: MuscleSetVolume = summary.volume(for: group)
            return WeeklyMuscleVolumeItem(
                group: group,
                categories: [
                    WeeklyMuscleVolumeItemCategory(muscle: group, role: .primary, value: volume.primarySets),
                    WeeklyMuscleVolumeItemCategory(muscle: group, role: .secondary, value: volume.secondarySets)
                ],
                unitSuffix: "",
                scale: summary.maxTotalSets
            )
        }
    }
}

// MARK: - Modelo de fila

/// Una categoría de la fila: qué músculo o porción representa, con qué papel y
/// cuántas series cuenta.
struct WeeklyMuscleVolumeItemCategory: Equatable {
    enum Role: Equatable {
        case primary
        case secondary
    }

    let muscle: MuscleGroup
    let role: Role
    let value: Int
}

struct WeeklyMuscleVolumeItem: Identifiable {
    let group: MuscleGroup
    /// Categorías de la fila, en orden de dibujo. El hombro usa cuatro; el
    /// resto de grupos, dos (objetivo y secundarias).
    let categories: [WeeklyMuscleVolumeItemCategory]
    /// Sufijo de la unidad cuando el valor no son series (` min`).
    let unitSuffix: String
    /// Escala compartida de la barra: el mayor volumen combinado de la semana.
    let scale: Int

    var id: String {
        return group.rawValue
    }

    var values: [Int] {
        return categories.map { (category: WeeklyMuscleVolumeItemCategory) -> Int in
            return max(category.value, 0)
        }
    }

    var totalValue: Int {
        return values.reduce(0) { (partial: Int, value: Int) -> Int in
            return partial + value
        }
    }
}

// MARK: - Fila

struct WeeklyMuscleVolumeRow: View {
    let item: WeeklyMuscleVolumeItem
    let labelWidth: CGFloat
    let barHeight: CGFloat

    var body: some View {
        HStack(spacing: 8.0) {
            Text(item.group.shortName.uppercased())
                .font(EndfieldFont.label(11.0, weight: .semibold))
                .foregroundStyle(EndfieldPalette.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: labelWidth, alignment: .trailing)

            GeometryReader { (proxy: GeometryProxy) in
                let available: CGFloat = max(proxy.size.width, 0.0)

                if item.categories.count == 2 {
                    twoSegmentBar(available: available)
                } else {
                    segmentedBar(available: available)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: barHeight)
        }
    }

    // MARK: Dos segmentos (resto de grupos)

    @ViewBuilder
    private func twoSegmentBar(available: CGFloat) -> some View {
        let primaryValue: Int = item.categories[0].value
        let secondaryValue: Int = item.categories[1].value
        let widths: WeeklyMuscleVolumeBarWidths = WeeklyMuscleVolumeBarWidths.widths(
            available: available,
            primarySets: primaryValue,
            secondarySets: secondaryValue,
            maxTotalSets: item.scale
        )
        let placement: WeeklyMuscleVolumeLabelPlacement = WeeklyMuscleVolumeLabelLayout.placement(
            available: available,
            widths: widths,
            primaryValue: primaryValue,
            secondaryValue: secondaryValue,
            primaryUnitSuffix: item.unitSuffix
        )

        ZStack(alignment: .leading) {
            track

            if widths.total > 0.0 {
                HStack(spacing: 0.0) {
                    if widths.primary > 0.0 {
                        Rectangle()
                            .fill(segmentColor(for: item.categories[0]))
                            .frame(width: widths.primary)
                    }

                    if widths.secondary > 0.0 {
                        Rectangle()
                            .fill(segmentColor(for: item.categories[1]))
                            .frame(width: widths.secondary)
                    }
                }
                .frame(height: barHeight)
                .clipShape(ChamferedRectangle(cut: 2.0))
            }

            frameBorder

            twoSegmentLabels(placement: placement, primaryValue: primaryValue, secondaryValue: secondaryValue)
        }
    }

    @ViewBuilder
    private func twoSegmentLabels(
        placement: WeeklyMuscleVolumeLabelPlacement,
        primaryValue: Int,
        secondaryValue: Int
    ) -> some View {
        if item.totalValue <= 0 {
            // Semana sin volumen: pista vacía y el cero en el patrón de siempre.
            valueLabel(
                text: "\(primaryValue)\(item.unitSuffix)",
                offset: 8.0,
                tint: EndfieldPalette.textPrimary,
                isInside: false,
                drawsBackground: false
            )
        } else {
            if let offset: CGFloat = placement.primaryOffset {
                valueLabel(
                    text: "\(primaryValue)\(item.unitSuffix)",
                    offset: offset,
                    tint: segmentColor(for: item.categories[0]),
                    isInside: placement.primaryInside,
                    drawsBackground: !placement.primaryInside
                )
            }

            if let offset: CGFloat = placement.secondaryOffset {
                valueLabel(
                    text: "\(secondaryValue)",
                    offset: offset,
                    tint: segmentColor(for: item.categories[1]),
                    isInside: placement.secondaryInside,
                    drawsBackground: !placement.secondaryInside
                )
            }
        }
    }

    // MARK: Varias categorías (fila de hombro)

    @ViewBuilder
    private func segmentedBar(available: CGFloat) -> some View {
        let values: [Int] = item.values
        let widths: WeeklyMuscleVolumeSegmentedWidths = WeeklyMuscleVolumeSegmentedWidths.widths(
            available: available,
            values: values,
            maxTotalSets: item.scale
        )
        let labels: [WeeklyMuscleVolumeSegmentLabel] = WeeklyMuscleVolumeSegmentLabelLayout.labels(
            available: available,
            widths: widths.segmentWidths,
            values: values,
            unitSuffix: item.unitSuffix
        )

        ZStack(alignment: .leading) {
            track

            if widths.total > 0.0 {
                HStack(spacing: 0.0) {
                    ForEach(Array(widths.segmentWidths.indices), id: \.self) { (index: Int) in
                        Rectangle()
                            .fill(segmentColor(for: item.categories[index]))
                            .frame(width: widths.segmentWidths[index])
                    }
                }
                .frame(height: barHeight)
                .clipShape(ChamferedRectangle(cut: 2.0))
            }

            frameBorder

            if item.totalValue <= 0 {
                valueLabel(
                    text: "0",
                    offset: 8.0,
                    tint: EndfieldPalette.textPrimary,
                    isInside: false,
                    drawsBackground: false
                )
            } else {
                ForEach(labels, id: \.index) { (label: WeeklyMuscleVolumeSegmentLabel) in
                    valueLabel(
                        text: "\(item.categories[label.index].value)",
                        offset: label.offset,
                        tint: segmentColor(for: item.categories[label.index]),
                        isInside: label.isInside,
                        drawsBackground: !label.isInside
                    )
                }
            }
        }
    }

    // MARK: Piezas compartidas

    private var track: some View {
        ChamferedRectangle(cut: 2.0)
            .fill(EndfieldPalette.bgElevated)
    }

    private var frameBorder: some View {
        ChamferedRectangle(cut: 2.0)
            .stroke(EndfieldPalette.borderSubtle, lineWidth: 1.0)
    }

    /// Color de una categoría. Sale de la paleta compartida, la misma que usa
    /// la leyenda: las porciones del deltoides tienen color propio y el trabajo
    /// general del hombro usa el gris de las series secundarias.
    private func segmentColor(for category: WeeklyMuscleVolumeItemCategory) -> Color {
        return WeeklyMuscleVolumePalette.color(for: category)
    }

    /// Un número dentro de su segmento se lee en negro, como hasta ahora. Si el
    /// segmento es demasiado estrecho el número sale al lado con una placa
    /// oscura, así sigue siendo legible sin agrandar la barra.
    private func valueLabel(
        text: String,
        offset: CGFloat,
        tint: Color,
        isInside: Bool,
        drawsBackground: Bool
    ) -> some View {
        Text(text)
            .font(EndfieldFont.mono(11.0, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(isInside ? EndfieldPalette.bgPrimary : tint)
            .fixedSize()
            .padding(.horizontal, drawsBackground ? 2.0 : 0.0)
            .background {
                if drawsBackground {
                    ChamferedRectangle(cut: 2.0)
                        .fill(EndfieldPalette.bgPrimary.opacity(0.82))
                }
            }
            .padding(.leading, offset)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Leyenda

/// Leyenda compacta de los colores de la gráfica.
///
/// Aparece justo debajo de las barras, dentro del mismo panel, y explica las
/// cinco categorías que el dibujo puede usar. Los elementos se reparten en una
/// rejilla adaptable: una fila en pantallas anchas y dos en un iPhone, sin
/// recortar los rótulos. La jerarquía es menor que la del gráfico: indicadores
/// de 9 pt, tipografía de 8 pt y color secundario.
struct WeeklyMuscleVolumeLegend: View {
    let entries: [WeeklyMuscleVolumeLegendEntry]

    init(entries: [WeeklyMuscleVolumeLegendEntry] = WeeklyMuscleVolumePalette.legend) {
        self.entries = entries
    }

    /// Anchuras que reparten las entradas sin desbordar: dos columnas en
    /// pantallas pequeñas y todas en una fila cuando hay espacio.
    private static let columns: [GridItem] = [
        GridItem(.adaptive(minimum: 128.0, maximum: 220.0), spacing: 8.0, alignment: .leading)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 6.0) {
            Rectangle()
                .fill(EndfieldPalette.borderSubtle)
                .frame(height: 1.0)

            LazyVGrid(columns: Self.columns, alignment: .leading, spacing: 5.0) {
                ForEach(entries) { (entry: WeeklyMuscleVolumeLegendEntry) in
                    entryRow(entry)
                }
            }

            Text(WeeklyMuscleVolumePalette.cardioNote)
                .font(EndfieldFont.mono(8.0))
                .foregroundStyle(EndfieldPalette.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Leyenda del volumen semanal")
    }

    private func entryRow(_ entry: WeeklyMuscleVolumeLegendEntry) -> some View {
        HStack(spacing: 5.0) {
            ChamferedRectangle(cut: 1.0)
                .fill(entry.color)
                .frame(width: 9.0, height: 9.0)
                .overlay {
                    ChamferedRectangle(cut: 1.0)
                        .stroke(Color.white.opacity(0.18), lineWidth: 0.5)
                }
                .fixedSize()

            Text(entry.title.uppercased())
                .font(EndfieldFont.label(8.0))
                .tracking(0.6)
                .foregroundStyle(EndfieldPalette.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
