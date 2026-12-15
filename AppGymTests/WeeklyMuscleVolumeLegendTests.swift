import XCTest
import SwiftUI
import SwiftData

@testable import AppGym

// MARK: - Leyenda del volumen semanal

/// Pruebas de la leyenda del gráfico de volumen.
///
/// La leyenda no calcula nada: solo explica los colores que dibuja
/// `WeeklyMuscleVolumeBarChart`. Lo que se fija aquí es que el color de cada
/// indicador es exactamente el que usa la barra, que no falta ninguna categoría
/// y que la leyenda no cambia según la semana.
final class WeeklyMuscleVolumeLegendTests: XCTestCase {

    private var container: ModelContainer!
    private var context: ModelContext!
    private let referenceDate: Date = Date(timeIntervalSince1970: 1_700_000_000)

    override func setUpWithError() throws {
        try super.setUpWithError()
        let schema: Schema = Schema(versionedSchema: AppSchemaV9.self)
        let configuration: ModelConfiguration = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try ModelContainer(for: schema, configurations: [configuration])
        context = ModelContext(container)
    }

    override func tearDownWithError() throws {
        context = nil
        container = nil
        try super.tearDownWithError()
    }

    // MARK: Utilidades

    private func category(
        _ muscle: MuscleGroup,
        _ role: WeeklyMuscleVolumeItemCategory.Role
    ) -> WeeklyMuscleVolumeItemCategory {
        return WeeklyMuscleVolumeItemCategory(muscle: muscle, role: role, value: 1)
    }

    private func exercise(
        _ name: String,
        primary: [MuscleGroup],
        secondary: [MuscleGroup],
        trackingMode: ExerciseTrackingMode = .reps
    ) -> Exercise {
        let created: Exercise = Exercise(
            name: name,
            muscleGroup: primary.first ?? .chest,
            trackingMode: trackingMode
        )
        created.primaryMuscles = primary
        created.secondaryMuscles = secondary
        context.insert(created)
        return created
    }

    private func session(
        endedAt endDate: Date,
        exercise: Exercise,
        reps: Int,
        sets: Int
    ) -> WorkoutSession {
        let created: WorkoutSession = WorkoutSession(
            startDate: endDate.addingTimeInterval(-3600.0),
            endDate: endDate,
            routineName: "Sesión de prueba"
        )
        context.insert(created)

        var logs: [WorkoutSetLog] = []
        for index in 0..<sets {
            let log: WorkoutSetLog = WorkoutSetLog(
                date: endDate,
                weight: 60.0,
                reps: reps,
                isCompleted: true,
                setNumber: index + 1,
                exercise: exercise,
                session: created
            )
            context.insert(log)
            logs.append(log)
        }
        created.setsCompleted = logs
        return created
    }

    // MARK: - Cobertura de la leyenda

    func testLegendExplainsEverySegmentExactlyOnce() {
        let legend: [WeeklyMuscleVolumeLegendEntry] = WeeklyMuscleVolumePalette.legend

        XCTAssertEqual(legend.count, WeeklyMuscleVolumeSegment.allCases.count)
        XCTAssertEqual(Set(legend.map(\.id)), Set(WeeklyMuscleVolumeSegment.allCases.map(\.rawValue)))
        XCTAssertEqual(Set(legend.map(\.title)).count, legend.count)

        for entry in legend {
            XCTAssertFalse(entry.title.trimmingCharacters(in: .whitespaces).isEmpty)
        }
    }

    func testEveryChartCategoryResolvesToALegendEntry() {
        let ids: Set<String> = Set(WeeklyMuscleVolumePalette.legend.map(\.id))

        for group in MuscleGroup.progressRows {
            for role in [WeeklyMuscleVolumeItemCategory.Role.primary, .secondary] {
                let segment: WeeklyMuscleVolumeSegment = WeeklyMuscleVolumePalette.segment(
                    for: category(group, role)
                )
                XCTAssertTrue(
                    ids.contains(segment.rawValue),
                    "La categoría \(group.rawValue)/\(role) no está en la leyenda"
                )
            }
        }
    }

    // MARK: - Colores reales

    func testLegendColoursMatchTheChartPalette() {
        XCTAssertEqual(
            WeeklyMuscleVolumePalette.segment(for: category(.chest, .primary)),
            .primary
        )
        XCTAssertEqual(
            WeeklyMuscleVolumePalette.segment(for: category(.chest, .secondary)),
            .secondary
        )
        XCTAssertEqual(
            WeeklyMuscleVolumePalette.segment(for: category(.deltoidLateral, .primary)),
            .lateralDeltoid
        )
        XCTAssertEqual(
            WeeklyMuscleVolumePalette.segment(for: category(.deltoidPosterior, .primary)),
            .posteriorDeltoid
        )
        XCTAssertEqual(
            WeeklyMuscleVolumePalette.segment(for: category(.shoulder, .secondary)),
            .shoulderSecondary
        )

        // El color del indicador es el mismo que el de la barra.
        for entry in WeeklyMuscleVolumePalette.legend {
            XCTAssertEqual(entry.color, WeeklyMuscleVolumePalette.color(for: entry.segment))
        }
    }

    func testTheIndicatorColourIsTheOneTheBarDraws() {
        // Cada categoría real del gráfico usa el color de su entrada.
        let pairs: [(WeeklyMuscleVolumeItemCategory, WeeklyMuscleVolumeSegment)] = [
            (category(.chest, .primary), .primary),
            (category(.triceps, .secondary), .secondary),
            (category(.deltoidAnterior, .primary), .primary),
            (category(.deltoidLateral, .primary), .lateralDeltoid),
            (category(.deltoidPosterior, .primary), .posteriorDeltoid),
            (category(.shoulder, .secondary), .shoulderSecondary)
        ]

        for (sample, segment) in pairs {
            let legendEntry: WeeklyMuscleVolumeLegendEntry? = WeeklyMuscleVolumePalette.legend.first { entry in
                return entry.segment == segment
            }
            XCTAssertNotNil(legendEntry)
            XCTAssertEqual(WeeklyMuscleVolumePalette.color(for: sample), legendEntry?.color)
        }
    }

    func testAnteriorDeltoidCountsAsObjectiveSeries() {
        XCTAssertEqual(
            WeeklyMuscleVolumePalette.segment(for: category(.deltoidAnterior, .primary)),
            .primary
        )
        XCTAssertEqual(
            WeeklyMuscleVolumePalette.color(for: category(.deltoidAnterior, .primary)),
            WeeklyMuscleVolumePalette.primary
        )
    }

    func testShoulderSecondaryIsGreyAndNotTheBlueOfOtherSecondaryMuscles() {
        let grey: Color = WeeklyMuscleVolumePalette.color(for: category(.shoulder, .secondary))
        let blue: Color = WeeklyMuscleVolumePalette.color(for: category(.chest, .secondary))

        XCTAssertEqual(grey, WeeklyMuscleVolumePalette.shoulderSecondary)
        XCTAssertNotEqual(grey, blue)
        XCTAssertNotEqual(grey, WeeklyMuscleVolumePalette.primary)
    }

    // MARK: - Independencia de los datos

    func testLegendDoesNotChangeWithTheWeek() {
        let before: [WeeklyMuscleVolumeLegendEntry] = WeeklyMuscleVolumePalette.legend

        // Semana vacía.
        let emptyWeek: WeeklyMuscleVolumeSummary = WeeklyMuscleVolumeService.summary(
            sessions: [],
            provenance: [:],
            referenceDate: referenceDate
        )
        XCTAssertEqual(emptyWeek.maxTotalSets, 0)

        // Semana con volumen real.
        let bench: Exercise = exercise("Press banca", primary: [.chest], secondary: [.triceps])
        let workout: WorkoutSession = session(
            endedAt: referenceDate.addingTimeInterval(-3600.0),
            exercise: bench,
            reps: 8,
            sets: 3
        )
        let loadedWeek: WeeklyMuscleVolumeSummary = WeeklyMuscleVolumeService.summary(
            sessions: [workout],
            provenance: [:],
            referenceDate: referenceDate
        )
        XCTAssertEqual(loadedWeek.volume(for: .chest).primarySets, 3)
        XCTAssertEqual(loadedWeek.volume(for: .triceps).secondarySets, 3)

        let after: [WeeklyMuscleVolumeLegendEntry] = WeeklyMuscleVolumePalette.legend
        XCTAssertEqual(before, after)
        XCTAssertEqual(after.count, WeeklyMuscleVolumeSegment.allCases.count)
    }

    func testLegendEntriesAreIndependentOfAnySubview() {
        // Dos leyendas con las mismas entradas son iguales y no dependen de un
        // estado de la pantalla.
        let first: WeeklyMuscleVolumeLegend = WeeklyMuscleVolumeLegend()
        let second: WeeklyMuscleVolumeLegend = WeeklyMuscleVolumeLegend()
        XCTAssertEqual(first.entries, second.entries)
        XCTAssertEqual(first.entries, WeeklyMuscleVolumePalette.legend)
    }

    // MARK: - Series y minutos

    func testCardioIsMeasuredInMinutesAndDoesNotAddSeries() {
        let bike: Exercise = exercise("Bici estática", primary: [.cardio], secondary: [], trackingMode: .minutes)
        let workout: WorkoutSession = session(
            endedAt: referenceDate.addingTimeInterval(-3600.0),
            exercise: bike,
            reps: 20,
            sets: 1
        )

        let summary: WeeklyMuscleVolumeSummary = WeeklyMuscleVolumeService.summary(
            sessions: [workout],
            provenance: [:],
            referenceDate: referenceDate
        )

        XCTAssertEqual(summary.cardioMinutes, 20)
        XCTAssertEqual(summary.volume(for: .cardio), MuscleSetVolume.zero)
        for group in MuscleGroup.progressRows where group != .cardio {
            XCTAssertEqual(summary.volume(for: group), MuscleSetVolume.zero)
        }

        // El cardio no añade un color nuevo a la leyenda.
        XCTAssertEqual(WeeklyMuscleVolumePalette.legend.count, WeeklyMuscleVolumeSegment.allCases.count)
        XCTAssertFalse(WeeklyMuscleVolumePalette.legend.contains { entry in
            return entry.title.uppercased().contains("CARDIO")
        })
    }

    func testTheCardioNoteExplainsBothMagnitudes() {
        let note: String = WeeklyMuscleVolumePalette.cardioNote
        XCTAssertTrue(note.contains("minutos"))
        XCTAssertTrue(note.contains("series"))
        XCTAssertTrue(note.contains("150"))
    }
}
