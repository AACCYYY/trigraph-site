import Foundation
import Combine

/// A single named countdown segment within a timer preset — "Focus" (25
/// minutes), "Break" (5 minutes), or a custom timer's own single segment
/// ("Reading", 20 minutes).
struct TimerPhase: Codable, Equatable {
    var label: String
    var duration: TimeInterval
}

/// A named sequence of phases that loops forever, wrapping back to the
/// first phase after the last one completes. Pomodoro is expressed as an
/// 8-phase preset (Focus/Break four times, with the fourth Break replaced
/// by a longer one) rather than special-cased logic — "long break every
/// 4th session" falls out naturally from simply cycling through a longer
/// phase list, rather than needing its own `% 4` bookkeeping. A custom
/// timer a person adds is just a single-phase preset, which loops back to
/// itself — effectively restarting — once it completes.
struct TimerPreset: Identifiable, Codable, Equatable {
    var id: String
    var name: String
    var phases: [TimerPhase]
}

/// A general-purpose looping countdown engine, driven entirely by whichever
/// `TimerPreset` is currently selected. Kept as the class name
/// `PomodoroTimer` for minimal disruption to existing call sites, even
/// though it's no longer Pomodoro-specific — Pomodoro is simply the
/// built-in preset at index 0. No settings UI beyond what lives directly on
/// the timer page itself: a preset picker and a compact "name + minutes"
/// field for adding a custom one.
final class PomodoroTimer: ObservableObject {
    @Published private(set) var presets: [TimerPreset]
    @Published private(set) var activePresetIndex: Int = 0
    @Published private(set) var phaseIndex: Int = 0
    @Published private(set) var remaining: TimeInterval
    @Published private(set) var isRunning = false

    /// Completed focus-like sessions and total minutes today — "focus-like"
    /// meaning any completed phase whose label doesn't match "break"
    /// (the same `isBreakLike`-style heuristic used elsewhere), so a
    /// completed custom timer for any task counts toward this the same way
    /// a completed Pomodoro Focus phase does. Resets at midnight, persisted
    /// across relaunch via `UserDefaults` the same way custom presets are.
    @Published private(set) var focusSessionsToday: Int = 0
    @Published private(set) var focusMinutesToday: Int = 0

    /// One entry per day that had at least one completed focus session —
    /// days with nothing done simply aren't recorded, rather than storing
    /// an ever-growing string of empty zeros. Populated at the same moment
    /// `rolloverStatsIfNewDay` would otherwise just discard the previous
    /// day's totals by resetting them to zero; capped to the most recent
    /// 35 days, enough for a 5-week heatmap.
    @Published private(set) var focusHistory: [DailyFocusRecord] = []

    struct DailyFocusRecord: Codable, Equatable {
        let date: Date
        let sessions: Int
        let minutes: Int
    }

    /// Fires whenever a phase completes and the next one begins (or the
    /// same one restarts, for a single-phase custom timer) — used to force
    /// the panel open to the timer page, the same way `NotchController`
    /// already does.
    var onPhaseChanged: (() -> Void)?

    private var timer: Timer?

    static let pomodoroPreset = TimerPreset(
        id: "pomodoro",
        name: "Pomodoro",
        phases: [
            TimerPhase(label: "Focus", duration: 25 * 60),
            TimerPhase(label: "Break", duration: 5 * 60),
            TimerPhase(label: "Focus", duration: 25 * 60),
            TimerPhase(label: "Break", duration: 5 * 60),
            TimerPhase(label: "Focus", duration: 25 * 60),
            TimerPhase(label: "Break", duration: 5 * 60),
            TimerPhase(label: "Focus", duration: 25 * 60),
            TimerPhase(label: "Long Break", duration: 15 * 60),
        ]
    )

    private static let customPresetsDefaultsKey = "sillCustomTimerPresets"
    private static let statsDateDefaultsKey = "sillFocusStatsDate"
    private static let statsSessionsDefaultsKey = "sillFocusSessionsToday"
    private static let statsMinutesDefaultsKey = "sillFocusMinutesToday"
    private static let historyDefaultsKey = "sillFocusHistory"

    init() {
        let custom = Self.loadCustomPresets()
        let allPresets = [Self.pomodoroPreset] + custom
        presets = allPresets
        remaining = allPresets[0].phases[0].duration

        // Rolls the stored stats to 0 first if a day has already passed
        // since they were last touched (e.g. Sill wasn't running at
        // midnight) — then this always reads back either those fresh
        // zeros or today's real, still-valid numbers, correctly either way.
        rolloverStatsIfNewDay()
        focusSessionsToday = UserDefaults.standard.integer(forKey: Self.statsSessionsDefaultsKey)
        focusMinutesToday = UserDefaults.standard.integer(forKey: Self.statsMinutesDefaultsKey)
        focusHistory = Self.loadHistory()
    }

    var activePreset: TimerPreset { presets[activePresetIndex] }
    var phase: TimerPhase { activePreset.phases[phaseIndex] }

    /// True for phase labels that look break-like ("Break", "Long Break") —
    /// a simple substring heuristic rather than a fixed enum, since phase
    /// labels are now arbitrary text for custom timers. Degrades gracefully:
    /// a custom timer's own label just never matches, and always renders
    /// with the plain "focus-style" treatment, which is a reasonable
    /// neutral default for a generic countdown.
    var isBreakLike: Bool {
        phase.label.localizedCaseInsensitiveContains("break")
    }

    // MARK: - Preset management

    func selectPreset(_ index: Int) {
        guard presets.indices.contains(index), index != activePresetIndex else { return }
        pause()
        activePresetIndex = index
        phaseIndex = 0
        remaining = presets[index].phases[0].duration
    }

    /// Adds a single-phase custom preset and persists it — unlike the rest
    /// of Sill's timer state (which resets on relaunch, same as the staged
    /// file and the deadline "already announced" tracking), a custom timer
    /// someone deliberately named and configured feels like data worth
    /// keeping, not ephemeral session state.
    func addCustomTimer(name: String, minutes: Double) {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, minutes > 0 else { return }
        let preset = TimerPreset(id: UUID().uuidString, name: trimmedName,
                                 phases: [TimerPhase(label: trimmedName, duration: minutes * 60)])
        presets.append(preset)
        saveCustomPresets()
    }

    /// Removes a custom preset by index — index 0 (Pomodoro) can't be
    /// removed, since it's the one thing guaranteed to always exist.
    func removeCustomTimer(at index: Int) {
        guard index > 0, presets.indices.contains(index) else { return }
        if activePresetIndex == index {
            selectPreset(0)
        } else if activePresetIndex > index {
            activePresetIndex -= 1
        }
        presets.remove(at: index)
        saveCustomPresets()
    }

    private static func loadCustomPresets() -> [TimerPreset] {
        guard let data = UserDefaults.standard.data(forKey: customPresetsDefaultsKey),
              let decoded = try? JSONDecoder().decode([TimerPreset].self, from: data) else {
            return []
        }
        return decoded
    }

    private func saveCustomPresets() {
        // Everything except the built-in Pomodoro preset at index 0 — that
        // one is a compile-time constant, never persisted, so there's
        // nothing to save it AS beyond just always reconstructing it fresh
        // at launch.
        let custom = Array(presets.dropFirst())
        guard let data = try? JSONEncoder().encode(custom) else { return }
        UserDefaults.standard.set(data, forKey: Self.customPresetsDefaultsKey)
    }

    // MARK: - Running

    func start() {
        guard !isRunning else { return }
        // A completed single-phase timer sits at remaining == 0 rather than
        // looping (see advancePhase). Without this, pressing Start directly
        // on a finished timer — a very natural thing to do, rather than
        // remembering to press Reset first — would tick straight to ≤0
        // again on the very next second and immediately "complete" a
        // second time.
        if remaining <= 0 {
            remaining = phase.duration
        }
        isRunning = true
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in self?.tick() }
        RunLoop.main.add(t, forMode: .common)
        timer = t
        updateFocusShortcut()
    }

    func pause() {
        isRunning = false
        timer?.invalidate()
        timer = nil
        Self.runShortcut(named: "Sill Focus Off")
    }

    func reset() {
        pause()
        phaseIndex = 0
        remaining = phase.duration
    }

    private func tick() {
        remaining -= 1
        if remaining <= 0 {
            advancePhase()
        }
    }

    /// Automatically continues into the next phase (wrapping back to the
    /// first after the last) rather than pausing and waiting for a manual
    /// "start next" tap — one fewer thing to babysit, and matches how a
    /// Live Activity-style timer would just keep going.
    /// Multi-phase presets (Pomodoro) auto-continue into the next phase —
    /// that's the actual point of Pomodoro, not something to change. A
    /// single-phase preset (any custom timer) is a different kind of
    /// thing: a one-off countdown for a specific task, not a cycle. Letting
    /// it silently loop back to itself and keep counting down forever was
    /// surprising, not useful — this stops it instead, the same way a
    /// kitchen timer just sits at zero once it's done rather than starting
    /// over on its own.
    private func advancePhase() {
        // Captured before mutating anything — `phase` reflects whatever just
        // finished, not whatever comes next.
        recordCompletion(phase)

        if activePreset.phases.count == 1 {
            remaining = 0
            pause()
            onPhaseChanged?()
            return
        }
        phaseIndex = (phaseIndex + 1) % activePreset.phases.count
        remaining = phase.duration
        onPhaseChanged?()
        updateFocusShortcut()
    }

    /// Runs a user-created Shortcut to toggle macOS Focus/Do Not Disturb —
    /// there is no public API to read or set Focus mode directly, so this is
    /// the only door in, and it requires a one-time setup step on the
    /// person's end: creating a Shortcut named exactly "Sill Focus On" (e.g.
    /// "Set Focus" to Do Not Disturb) and one named "Sill Focus Off" (e.g.
    /// "Turn Off Focus") in Shortcuts.app. Checked which phase is currently
    /// active via `isBreakLike` — the same check already driving the timer
    /// page's ring colour and icon — so a break phase turns Focus off, any
    /// other phase (including a custom timer) turns it on.
    private func updateFocusShortcut() {
        Self.runShortcut(named: isBreakLike ? "Sill Focus Off" : "Sill Focus On")
    }

    /// `shortcuts run <name>` via `/usr/bin/shortcuts` — the same
    /// `Process`-based subprocess pattern already used for Apple Events
    /// elsewhere in this app (see `MediaController.runOSA`), just a
    /// different executable. Deliberately doesn't wait for the process to
    /// exit or check its result: if the named Shortcut doesn't exist yet
    /// (the person hasn't done the one-time setup), this fails silently and
    /// harmlessly rather than blocking the timer or surfacing an error for
    /// something that's genuinely optional.
    private static func runShortcut(named name: String) {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/shortcuts")
        proc.arguments = ["run", name]
        proc.standardOutput = FileHandle.nullDevice
        proc.standardError = FileHandle.nullDevice
        proc.standardInput = FileHandle.nullDevice
        try? proc.run()
    }

    /// "Focus-like" mirrors the view layer's `isBreakLike` heuristic —
    /// a completed break doesn't count toward the daily total, but a
    /// completed custom timer for any task does, since its own label is
    /// never going to contain the word "break" unless someone deliberately
    /// named it that.
    private func recordCompletion(_ completedPhase: TimerPhase) {
        guard !completedPhase.label.localizedCaseInsensitiveContains("break") else { return }
        rolloverStatsIfNewDay()
        focusSessionsToday += 1
        focusMinutesToday += Int(completedPhase.duration / 60)
        UserDefaults.standard.set(focusSessionsToday, forKey: Self.statsSessionsDefaultsKey)
        UserDefaults.standard.set(focusMinutesToday, forKey: Self.statsMinutesDefaultsKey)
    }

    /// Checked both at launch and before every completion, in case Sill
    /// happens to stay running across midnight mid-session.
    private func rolloverStatsIfNewDay() {
        let today = Calendar.current.startOfDay(for: Date())
        let storedDate = UserDefaults.standard.object(forKey: Self.statsDateDefaultsKey) as? Date
        guard storedDate == nil || !Calendar.current.isDate(storedDate!, inSameDayAs: today) else { return }

        // The previous day's totals are about to be reset to zero below —
        // this is the one moment to capture them into history first. Only
        // when there actually was a previous day recorded (storedDate is
        // nil on the very first launch ever, with no "yesterday" to save)
        // and only when something was actually done that day, so a string
        // of days Sill wasn't even open on doesn't pad out the history
        // with empty entries.
        if let storedDate, focusSessionsToday > 0 {
            var history = Self.loadHistory()
            history.removeAll { Calendar.current.isDate($0.date, inSameDayAs: storedDate) }
            history.append(DailyFocusRecord(date: storedDate, sessions: focusSessionsToday, minutes: focusMinutesToday))
            history.sort { $0.date < $1.date }
            if history.count > 35 {
                history.removeFirst(history.count - 35)
            }
            Self.saveHistory(history)
            focusHistory = history
        }

        focusSessionsToday = 0
        focusMinutesToday = 0
        UserDefaults.standard.set(today, forKey: Self.statsDateDefaultsKey)
        UserDefaults.standard.set(0, forKey: Self.statsSessionsDefaultsKey)
        UserDefaults.standard.set(0, forKey: Self.statsMinutesDefaultsKey)
    }

    private static func loadHistory() -> [DailyFocusRecord] {
        guard let data = UserDefaults.standard.data(forKey: historyDefaultsKey),
              let decoded = try? JSONDecoder().decode([DailyFocusRecord].self, from: data)
        else { return [] }
        return decoded
    }

    private static func saveHistory(_ history: [DailyFocusRecord]) {
        guard let data = try? JSONEncoder().encode(history) else { return }
        UserDefaults.standard.set(data, forKey: historyDefaultsKey)
    }

    var progress: Double {
        1 - (remaining / phase.duration)
    }
}
