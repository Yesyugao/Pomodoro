import Foundation
import Observation
import UserNotifications

enum SessionKind: String, CaseIterable, Identifiable {
    case focus
    case shortBreak
    case longBreak

    var id: String { rawValue }

    var title: String {
        switch self {
        case .focus:
            return "专注"
        case .shortBreak:
            return "短休息"
        case .longBreak:
            return "长休息"
        }
    }

    var icon: String {
        switch self {
        case .focus:
            return "brain.head.profile"
        case .shortBreak:
            return "cup.and.saucer.fill"
        case .longBreak:
            return "leaf.fill"
        }
    }
}

private enum PomodoroKeys {
    static let focusMinutes = "pomodoro.focusMinutes"
    static let shortBreakMinutes = "pomodoro.shortBreakMinutes"
    static let longBreakMinutes = "pomodoro.longBreakMinutes"
    static let sessionsBeforeLongBreak = "pomodoro.sessionsBeforeLongBreak"
    static let autoStartNext = "pomodoro.autoStartNext"
    static let completedToday = "pomodoro.completedToday"
    static let focusMinutesToday = "pomodoro.focusMinutesToday"
    static let statsDay = "pomodoro.statsDay"
}

/// Owns the countdown, session cycle, persisted settings, daily statistics
/// and the local notification scheduled for the end of the running session.
@MainActor
@Observable
final class PomodoroModel {
    static let focusRange = 5...90
    static let shortBreakRange = 1...30
    static let longBreakRange = 5...60
    static let cycleRange = 2...8

    private(set) var kind: SessionKind = .focus
    private(set) var isRunning = false
    private(set) var remainingSeconds = 0
    private(set) var totalSeconds = 0
    private(set) var completedInCycle = 0
    private(set) var completedToday = 0
    private(set) var focusMinutesToday = 0
    /// Incremented whenever a session runs to zero. Views use it to trigger feedback.
    private(set) var completionCount = 0

    var focusMinutes = 25 {
        didSet {
            guard focusMinutes != oldValue else { return }
            defaults.set(focusMinutes, forKey: PomodoroKeys.focusMinutes)
            refreshFreshSessionIfNeeded(for: .focus)
        }
    }

    var shortBreakMinutes = 5 {
        didSet {
            guard shortBreakMinutes != oldValue else { return }
            defaults.set(shortBreakMinutes, forKey: PomodoroKeys.shortBreakMinutes)
            refreshFreshSessionIfNeeded(for: .shortBreak)
        }
    }

    var longBreakMinutes = 15 {
        didSet {
            guard longBreakMinutes != oldValue else { return }
            defaults.set(longBreakMinutes, forKey: PomodoroKeys.longBreakMinutes)
            refreshFreshSessionIfNeeded(for: .longBreak)
        }
    }

    var sessionsBeforeLongBreak = 4 {
        didSet {
            guard sessionsBeforeLongBreak != oldValue else { return }
            defaults.set(sessionsBeforeLongBreak, forKey: PomodoroKeys.sessionsBeforeLongBreak)
            if completedInCycle > sessionsBeforeLongBreak {
                completedInCycle = sessionsBeforeLongBreak
            }
        }
    }

    var autoStartNext = false {
        didSet {
            guard autoStartNext != oldValue else { return }
            defaults.set(autoStartNext, forKey: PomodoroKeys.autoStartNext)
        }
    }

    private let defaults: UserDefaults
    private var endDate: Date?
    private var statsDay: String
    private var notificationToken = 0
    private let notificationID = "pomodoro.session.finished"

    init(defaults: UserDefaults = .standard) {
        let focus = Self.storedInt(
            PomodoroKeys.focusMinutes,
            fallback: 25,
            in: Self.focusRange,
            defaults: defaults
        )
        let shortBreak = Self.storedInt(
            PomodoroKeys.shortBreakMinutes,
            fallback: 5,
            in: Self.shortBreakRange,
            defaults: defaults
        )
        let longBreak = Self.storedInt(
            PomodoroKeys.longBreakMinutes,
            fallback: 15,
            in: Self.longBreakRange,
            defaults: defaults
        )
        let cycle = Self.storedInt(
            PomodoroKeys.sessionsBeforeLongBreak,
            fallback: 4,
            in: Self.cycleRange,
            defaults: defaults
        )

        let today = Self.dayKey()
        let storedDay = defaults.string(forKey: PomodoroKeys.statsDay)
        let isSameDay = storedDay == today
        let loadedToday = isSameDay ? max(0, defaults.integer(forKey: PomodoroKeys.completedToday)) : 0
        let loadedMinutes = isSameDay ? max(0, defaults.integer(forKey: PomodoroKeys.focusMinutesToday)) : 0

        self.defaults = defaults
        self.focusMinutes = focus
        self.shortBreakMinutes = shortBreak
        self.longBreakMinutes = longBreak
        self.sessionsBeforeLongBreak = cycle
        self.autoStartNext = defaults.bool(forKey: PomodoroKeys.autoStartNext)
        self.statsDay = today
        self.completedToday = loadedToday
        self.focusMinutesToday = loadedMinutes
        self.totalSeconds = focus * 60
        self.remainingSeconds = focus * 60

        if !isSameDay {
            defaults.set(today, forKey: PomodoroKeys.statsDay)
            defaults.set(0, forKey: PomodoroKeys.completedToday)
            defaults.set(0, forKey: PomodoroKeys.focusMinutesToday)
        }
    }

    // MARK: - Derived state

    var progress: Double {
        guard totalSeconds > 0 else { return 0 }
        let elapsed = Double(totalSeconds - remainingSeconds) / Double(totalSeconds)
        return min(1, max(0, elapsed))
    }

    var formattedTime: String {
        let minutes = remainingSeconds / 60
        let seconds = remainingSeconds % 60
        return String(format: "%02d:%02d", minutes, seconds)
    }

    var primaryActionTitle: String {
        if isRunning { return "暂停" }
        if remainingSeconds < totalSeconds { return "继续" }
        switch kind {
        case .focus:
            return "开始专注"
        case .shortBreak:
            return "开始休息"
        case .longBreak:
            return "开始长休息"
        }
    }

    var primaryActionIcon: String {
        isRunning ? "pause.fill" : "play.fill"
    }

    var statusText: String {
        if isRunning {
            return kind == .focus ? "保持专注" : "放松休息"
        }
        if remainingSeconds < totalSeconds {
            return "已暂停"
        }
        switch kind {
        case .focus:
            return "准备开始"
        case .shortBreak:
            return "短暂休息"
        case .longBreak:
            return "恢复能量"
        }
    }

    var canReset: Bool {
        isRunning || remainingSeconds != totalSeconds
    }

    // MARK: - Timer control

    func toggleRunning() {
        if isRunning {
            pause()
        } else {
            start()
        }
    }

    func reset() {
        cancelNotification()
        isRunning = false
        endDate = nil
        totalSeconds = durationSeconds(for: kind)
        remainingSeconds = totalSeconds
    }

    func select(kind newKind: SessionKind) {
        guard newKind != kind else { return }
        cancelNotification()
        isRunning = false
        endDate = nil
        if newKind != .longBreak && completedInCycle >= sessionsBeforeLongBreak {
            completedInCycle = 0
        }
        kind = newKind
        totalSeconds = durationSeconds(for: newKind)
        remainingSeconds = totalSeconds
    }

    /// Moves to the next stage without crediting the current session.
    func skip() {
        let shouldKeepRunning = isRunning
        cancelNotification()
        isRunning = false
        endDate = nil
        advance(after: kind, completed: false, autoStart: shouldKeepRunning)
    }

    /// Reconciles elapsed time after the app returns to the foreground.
    func refresh() {
        rollStatsIfNeeded()
        if isRunning {
            tick()
        }
    }

    /// Called by the view's timer loop a few times a second while running.
    func tick() {
        guard isRunning, let endDate else { return }
        let updated = max(0, Int(ceil(endDate.timeIntervalSinceNow)))
        if updated != remainingSeconds {
            remainingSeconds = updated
        }
        if updated <= 0 {
            completeCurrentSession()
        }
    }

    // MARK: - Session transitions

    private func start() {
        if remainingSeconds <= 0 || remainingSeconds > totalSeconds {
            totalSeconds = durationSeconds(for: kind)
            remainingSeconds = totalSeconds
        }
        endDate = Date().addingTimeInterval(TimeInterval(remainingSeconds))
        isRunning = true
        scheduleNotification(for: kind)
    }

    private func pause() {
        guard isRunning else { return }
        let updated = endDate.map { max(0, Int(ceil($0.timeIntervalSinceNow))) } ?? remainingSeconds
        // If the session just ran out, finish it while `isRunning` is still
        // true so the completion is credited rather than silently dropped.
        if updated <= 0 {
            remainingSeconds = 0
            completeCurrentSession()
            return
        }
        remainingSeconds = updated
        isRunning = false
        endDate = nil
        cancelNotification()
    }

    private func completeCurrentSession() {
        guard isRunning else { return }
        let finished = kind
        isRunning = false
        endDate = nil
        remainingSeconds = 0
        cancelNotification()
        rollStatsIfNeeded()
        advance(after: finished, completed: true, autoStart: autoStartNext)
    }

    private func advance(after finished: SessionKind, completed: Bool, autoStart: Bool) {
        if completed {
            completionCount += 1
            if finished == .focus {
                completedInCycle = min(completedInCycle + 1, sessionsBeforeLongBreak)
                completedToday += 1
                focusMinutesToday += max(1, totalSeconds / 60)
                persistStats()
            }
        }

        let nextKind: SessionKind
        switch finished {
        case .focus:
            nextKind = completedInCycle >= sessionsBeforeLongBreak ? .longBreak : .shortBreak
        case .shortBreak:
            nextKind = .focus
            if completedInCycle >= sessionsBeforeLongBreak {
                completedInCycle = 0
            }
        case .longBreak:
            completedInCycle = 0
            nextKind = .focus
        }

        prepare(nextKind)
        if autoStart {
            start()
        }
    }

    private func prepare(_ newKind: SessionKind) {
        kind = newKind
        totalSeconds = durationSeconds(for: newKind)
        remainingSeconds = totalSeconds
        endDate = nil
        isRunning = false
    }

    // MARK: - Settings helpers

    private func durationSeconds(for session: SessionKind) -> Int {
        switch session {
        case .focus:
            return focusMinutes * 60
        case .shortBreak:
            return shortBreakMinutes * 60
        case .longBreak:
            return longBreakMinutes * 60
        }
    }

    /// Updates the displayed duration only when that session has not begun yet.
    private func refreshFreshSessionIfNeeded(for session: SessionKind) {
        guard !isRunning, kind == session, remainingSeconds == totalSeconds else { return }
        totalSeconds = durationSeconds(for: session)
        remainingSeconds = totalSeconds
    }

    // MARK: - Daily statistics

    private func rollStatsIfNeeded() {
        let today = Self.dayKey()
        guard statsDay != today else { return }
        statsDay = today
        completedToday = 0
        focusMinutesToday = 0
        persistStats()
    }

    private func persistStats() {
        defaults.set(statsDay, forKey: PomodoroKeys.statsDay)
        defaults.set(completedToday, forKey: PomodoroKeys.completedToday)
        defaults.set(focusMinutesToday, forKey: PomodoroKeys.focusMinutesToday)
    }

    private static func storedInt(
        _ key: String,
        fallback: Int,
        in range: ClosedRange<Int>,
        defaults: UserDefaults
    ) -> Int {
        guard defaults.object(forKey: key) != nil else { return fallback }
        return min(max(defaults.integer(forKey: key), range.lowerBound), range.upperBound)
    }

    private static func dayKey(for date: Date = Date()) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(components.year ?? 0)-\(components.month ?? 0)-\(components.day ?? 0)"
    }

    // MARK: - Local notifications

    private func scheduleNotification(for session: SessionKind) {
        cancelNotification()
        let token = notificationToken
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        switch session {
        case .focus:
            content.title = "专注时间结束"
            content.body = "做得不错！休息一下，让大脑恢复能量。"
        case .shortBreak:
            content.title = "短休息结束"
            content.body = "准备好开始下一个番茄了吗？"
        case .longBreak:
            content.title = "长休息结束"
            content.body = "精力已恢复，开始新一轮专注吧。"
        }
        content.sound = .default

        Task { [weak self] in
            let settings = await center.notificationSettings()
            var authorized = settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
            if settings.authorizationStatus == .notDetermined {
                authorized = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
            }
            guard authorized,
                  let self,
                  self.notificationToken == token,
                  self.isRunning else { return }

            // Compute the delay after any permission prompt so the alert still
            // lands when the session actually ends.
            let delay = max(1, self.endDate?.timeIntervalSinceNow ?? 1)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)
            let request = UNNotificationRequest(
                identifier: self.notificationID,
                content: content,
                trigger: trigger
            )
            try? await center.add(request)
        }
    }

    private func cancelNotification() {
        notificationToken += 1
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [notificationID])
    }
}
