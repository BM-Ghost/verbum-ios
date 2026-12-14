import SwiftUI

@MainActor
final class CalendarViewModel: ObservableObject {
    @Published var selectedDate: Date = Date()
    @Published var selectedDay: LiturgicalDay
    @Published var monthDays: [Date] = []
    @Published var monthTitle: String = ""
    @Published var isLoadingCalendar = false

    private let engine = LiturgicalCalendarEngine()
    private let calendarService: LiturgicalCalendarService
    private var hydratedDays: [String: LiturgicalDay] = [:]
    private var hydrationTask: Task<Void, Never>?

    init(calendarService: LiturgicalCalendarService = .shared) {
        self.calendarService = calendarService
        self.selectedDay = LiturgicalCalendarEngine().getLiturgicalDay(date: Date())
        loadMonth()
    }

    func selectDate(_ date: Date) {
        let monthChanged = !Calendar.current.isDate(date, equalTo: selectedDate, toGranularity: .month)
        selectedDate = date
        selectedDay = getLiturgicalDay(for: date)
        if monthChanged {
            loadMonth()
        }
    }

    func getLiturgicalDay(for date: Date) -> LiturgicalDay {
        let key = LiturgicalCalendarService.dateKey(for: date)
        return hydratedDays[key] ?? engine.getLiturgicalDay(date: date)
    }

    func loadMonth() {
        let cal = Calendar.current
        let monthStart = cal.date(from: cal.dateComponents([.year, .month], from: selectedDate))!
        let monthFormatter = DateFormatter()
        monthFormatter.dateFormat = "MMMM yyyy"
        monthTitle = monthFormatter.string(from: monthStart)

        let firstWeekday = cal.component(.weekday, from: monthStart)
        let offset = firstWeekday - cal.firstWeekday
        let normalizedOffset = offset < 0 ? offset + 7 : offset
        let gridStart = cal.date(byAdding: .day, value: -normalizedOffset, to: monthStart)!

        let days = (0..<42).map { idx in
            cal.date(byAdding: .day, value: idx, to: gridStart)!
        }
        monthDays = days
        hydrateVisibleYears(for: days)
    }

    func nextMonth() {
        guard let next = Calendar.current.date(byAdding: .month, value: 1, to: selectedDate) else { return }
        selectedDate = next
        selectedDay = getLiturgicalDay(for: next)
        loadMonth()
    }

    func previousMonth() {
        guard let prev = Calendar.current.date(byAdding: .month, value: -1, to: selectedDate) else { return }
        selectedDate = prev
        selectedDay = getLiturgicalDay(for: prev)
        loadMonth()
    }

    func goToToday() {
        let today = Date()
        selectedDate = today
        selectedDay = getLiturgicalDay(for: today)
        loadMonth()
    }

    // MARK: - LitCal Hydration

    private func hydrateVisibleYears(for days: [Date]) {
        let years = Set(days.map { Calendar.current.component(.year, from: $0) })
        hydrationTask?.cancel()
        isLoadingCalendar = true

        hydrationTask = Task { [weak self] in
            guard let self else { return }
            var merged = self.hydratedDays
            for year in years {
                if let yearMap = try? await self.calendarService.calendar(forYear: year) {
                    merged.merge(yearMap) { _, new in new }
                }
            }
            guard !Task.isCancelled else { return }
            self.hydratedDays = merged
            self.selectedDay = self.getLiturgicalDay(for: self.selectedDate)
            self.isLoadingCalendar = false
        }
    }
}
