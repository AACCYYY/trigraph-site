import EventKit
import Foundation

/// Watches locally-subscribed calendars AND Reminders lists for upcoming
/// deadlines via EventKit — the same public framework any calendar or
/// reminders app uses to read local data. Once a calendar (like a
/// ManageBac `webcal://` export) is added in System Settings > Internet
/// Accounts, its events land in the same local store every app queries
/// through here. No ManageBac API key, no login, no scraping — this only
/// ever sees what's already sitting in the Mac's own Calendar/Reminders
/// database.
///
/// Calendar events and Reminders tasks require SEPARATE authorization in
/// EventKit — `.event` and `.reminder` are distinct entity types with their
/// own independent permission grants, even though both go through the same
/// `EKEventStore`. Granting one does not grant the other.
final class CalendarDeadlines: ObservableObject {
    struct Deadline: Equatable, Identifiable {
        var id: String
        var title: String
        var dueDate: Date
        /// True for a Reminders task, false for a Calendar event — used
        /// only to pick a slightly different icon on the assignments page.
        var isReminder: Bool = false
        /// Calendar events only: when it ends, and whether it's an all-day
        /// event (all-day ones never count as "now"/"next").
        var endDate: Date? = nil
        var isAllDay: Bool = false
        /// A Zoom / Google Meet / Teams / Webex / FaceTime link found in the
        /// event's URL, location or notes — what the Join button opens.
        var meetingURL: URL? = nil
    }

    /// Fired once per event, a minute before it starts, if it has a
    /// meeting link (for the "Join" pop-up).
    var onMeetingStarting: ((Deadline) -> Void)?
    private var announcedMeetings: Set<String> = []

    /// Meeting services recognised in links. Matched against the whole
    /// link, so ordinary web pages in event notes aren't mistaken for calls.
    private static let meetingPattern = try? NSRegularExpression(
        pattern: #"https?://[^\s<>"]*(?:zoom\.us/(?:j|my|w)/|meet\.google\.com/|teams\.microsoft\.com/l/meetup-join|teams\.live\.com/meet|webex\.com/(?:meet|join|[^\s/]+/j\.php)|whereby\.com/|facetime\.apple\.com/join)[^\s<>"]*"#,
        options: [.caseInsensitive])

    static func meetingLink(in texts: [String?]) -> URL? {
        guard let regex = meetingPattern else { return nil }
        for text in texts.compactMap({ $0 }) {
            let ns = text as NSString
            if let match = regex.firstMatch(in: text, range: NSRange(location: 0, length: ns.length)) {
                let link = ns.substring(with: match.range)
                    .trimmingCharacters(in: CharacterSet(charactersIn: ".,;)>]"))
                if let url = URL(string: link) { return url }
            }
        }
        return nil
    }

    /// The nearest deadline within the 24-hour lookahead — kept for the
    /// existing "something's coming up" HUD.
    @Published private(set) var nextDeadline: Deadline?
    /// Everything within the broader list window, calendar events and
    /// Reminders tasks combined and sorted together — for the assignments
    /// page, which wants more than just the single nearest one.
    @Published private(set) var upcoming: [Deadline] = []
    /// True once the person has denied (or never granted) Calendar access.
    @Published private(set) var authorizationDenied = false
    /// Same, but for Reminders specifically — a separate grant from
    /// Calendar (see the type-level note above).
    @Published private(set) var remindersAuthorizationDenied = false

    /// Fires once per newly-seen deadline as it enters the 24-hour lookahead
    /// — not every poll, so it doesn't nag about the same assignment
    /// repeatedly.
    var onNewDeadlineApproaching: ((Deadline) -> Void)?
    /// Fires once per deadline as it crosses 30 minutes before its due
    /// time — independent of the lookahead trigger above, and checked
    /// against EVERY upcoming deadline, not just the nearest one, since a
    /// day with several assignments due needs a heads-up for each.
    var onDeadlineReminderDue: ((Deadline) -> Void)?

    private let store = EKEventStore()
    private var timer: Timer?
    private var announcedApproaching: Set<String> = []
    private var announcedReminder: Set<String> = []

    /// Held separately since events fetch synchronously but reminders fetch
    /// asynchronously (see `refreshReminders`) — each source updates its own
    /// half, and `recombine()` merges whichever is currently known whenever
    /// either half changes, rather than the two racing to overwrite `upcoming`.
    private var eventDeadlines: [Deadline] = []
    private var reminderDeadlines: [Deadline] = []

    private var remindersAuthorized = false

    /// How far ahead counts as "coming up" for the single-nearest HUD —
    /// long enough to be useful notice, short enough not to fire for
    /// something a week out.
    private let lookahead: TimeInterval = 24 * 60 * 60
    /// How far ahead the assignments PAGE looks — broader than the
    /// lookahead above, since a list of upcoming work is more useful further
    /// out than a single "coming up" popup would be.
    private let listWindow: TimeInterval = 7 * 24 * 60 * 60
    /// Lead time for the 30-minutes-before reminder.
    private let reminderLeadTime: TimeInterval = 30 * 60

    func start() {
        requestEventAccessIfNeeded()
        requestReminderAccessIfNeeded()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Authorization

    /// macOS 14 replaced `requestAccess` with full-access requests; the old
    /// call is refused without a prompt in apps built with a current SDK.
    private func requestAccess(to type: EKEntityType, _ done: @escaping (Bool) -> Void) {
        #if SILLTEST
        done(false); return // no permission dialog in front of the test
        #else
        if #available(macOS 14.0, *) {
            if type == .event {
                store.requestFullAccessToEvents { granted, _ in done(granted) }
            } else {
                store.requestFullAccessToReminders { granted, _ in done(granted) }
            }
        } else {
            store.requestAccess(to: type) { granted, _ in done(granted) }
        }
        #endif
    }

    private static func hasAccess(_ type: EKEntityType) -> Bool {
        let status = EKEventStore.authorizationStatus(for: type)
        if #available(macOS 14.0, *) { return status == .fullAccess }
        return status == .authorized
    }

    private func requestEventAccessIfNeeded() {
        switch (Self.hasAccess(.event), EKEventStore.authorizationStatus(for: .event)) {
        case (true, _):
            beginPolling()
        case (_, .notDetermined):
            requestAccess(to: .event) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.beginPolling()
                    } else {
                        self?.authorizationDenied = true
                    }
                }
            }
        default:
            authorizationDenied = true
        }
    }

    private func requestReminderAccessIfNeeded() {
        switch (Self.hasAccess(.reminder), EKEventStore.authorizationStatus(for: .reminder)) {
        case (true, _):
            remindersAuthorized = true
            refreshReminders()
        case (_, .notDetermined):
            requestAccess(to: .reminder) { [weak self] granted in
                DispatchQueue.main.async {
                    if granted {
                        self?.remindersAuthorized = true
                        self?.refreshReminders()
                    } else {
                        self?.remindersAuthorizationDenied = true
                    }
                }
            }
        default:
            remindersAuthorizationDenied = true
        }
    }

    // MARK: - Polling

    private func beginPolling() {
        refreshEvents()
        // 60s rather than a longer interval: the 30-minute reminder needs to
        // fire reasonably close to its actual 30-minute mark, and a longer
        // poll could let it drift by nearly that much. A local EventKit
        // query is cheap — no network involved — so polling this often costs
        // essentially nothing.
        let t = Timer(timeInterval: 60, repeats: true) { [weak self] _ in
            self?.refreshEvents()
            self?.refreshReminders()
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func refreshEvents() {
        let now = Date()
        let horizon = now.addingTimeInterval(listWindow)
        // `calendars: nil` means every calendar the person has, not just the
        // ManageBac one specifically — including a school calendar someone
        // has subscribed to is exactly the point, but it does mean anything
        // else on their calendar within the window shows up too.
        let predicate = store.predicateForEvents(withStart: now, end: horizon, calendars: nil)
        eventDeadlines = store.events(matching: predicate)
            .sorted { $0.startDate < $1.startDate }
            .map { event in
                // eventIdentifier is stable enough to track "have I already
                // reminded for this" within a single run — good enough here,
                // since these sets reset on relaunch anyway and re-announcing
                // once after a restart is a minor, acceptable redundancy
                // rather than a real problem.
                Deadline(id: event.eventIdentifier ?? UUID().uuidString,
                        title: event.title ?? L("Untitled"),
                        dueDate: event.startDate,
                        isReminder: false,
                        endDate: event.endDate,
                        isAllDay: event.isAllDay,
                        meetingURL: Self.meetingLink(in: [event.url?.absoluteString,
                                                          event.location, event.notes]))
            }
        recombine()
    }

    /// Reminders fetch asynchronously in EventKit, unlike events — there is
    /// no synchronous equivalent to `store.events(matching:)` for reminders.
    private func refreshReminders() {
        guard remindersAuthorized else { return }
        let now = Date()
        let horizon = now.addingTimeInterval(listWindow)
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: now, ending: horizon,
                                                               calendars: nil)
        store.fetchReminders(matching: predicate) { [weak self] reminders in
            DispatchQueue.main.async {
                self?.reminderDeadlines = (reminders ?? []).compactMap { reminder in
                    guard let components = reminder.dueDateComponents,
                          let due = Calendar.current.date(from: components) else { return nil }
                    return Deadline(id: reminder.calendarItemIdentifier,
                                    title: reminder.title ?? L("Untitled"),
                                    dueDate: due,
                                    isReminder: true)
                }
                self?.recombine()
            }
        }
    }

    // MARK: - Now / next (status page)

    /// A timed calendar event happening right now, if any.
    var currentEvent: Deadline? {
        let now = Date()
        return eventDeadlines.first { event in
            !event.isAllDay && event.dueDate <= now && (event.endDate ?? event.dueDate) > now
        }
    }

    /// The next timed calendar event starting within 12 hours, if any.
    var nextEvent: Deadline? {
        let now = Date()
        let horizon = now.addingTimeInterval(12 * 60 * 60)
        return eventDeadlines.first { event in
            !event.isAllDay && event.dueDate > now && event.dueDate <= horizon
        }
    }

    /// Merges whichever of events/reminders is currently known and re-runs
    /// the lookahead/reminder checks — called after either source updates,
    /// since they refresh independently (one sync, one async) rather than
    /// always both being fresh at the same moment.
    private func recombine() {
        let now = Date()
        let deadlines = (eventDeadlines + reminderDeadlines).sorted { $0.dueDate < $1.dueDate }
        upcoming = deadlines

        if let soonest = deadlines.first(where: { $0.dueDate <= now.addingTimeInterval(lookahead) }) {
            nextDeadline = soonest
            if !announcedApproaching.contains(soonest.id) {
                announcedApproaching.insert(soonest.id)
                onNewDeadlineApproaching?(soonest)
            }
        } else {
            nextDeadline = nil
        }

        // "Join" pop-up: from 1 minute before a call starts until 5 minutes
        // into it (so a Mac that just woke up still offers it), once each.
        for event in eventDeadlines where event.meetingURL != nil && !event.isAllDay {
            let untilStart = event.dueDate.timeIntervalSince(now)
            guard untilStart <= 60, untilStart > -5 * 60,
                  !announcedMeetings.contains(event.id) else { continue }
            announcedMeetings.insert(event.id)
            onMeetingStarting?(event)
        }

        for deadline in deadlines {
            let timeUntilDue = deadline.dueDate.timeIntervalSince(now)
            guard timeUntilDue > 0, timeUntilDue <= reminderLeadTime,
                  !announcedReminder.contains(deadline.id) else { continue }
            announcedReminder.insert(deadline.id)
            onDeadlineReminderDue?(deadline)
        }
    }
}

#if SILLTEST
extension CalendarDeadlines {
    func testFill() {
        stop()
        authorizationDenied = false
        upcoming = ["History essay", "Physics problem set", "French oral recording", "Maths IA draft two", "Chemistry lab report on titration", "Read chapters 4 to 6", "Economics quiz", "Karate class plan", "Pay phone bill", "Book dentist"].enumerated().map {
            Deadline(id: "\($0.offset)", title: $0.element, dueDate: Date().addingTimeInterval(Double($0.offset + 1) * 9000), isReminder: $0.offset % 3 == 1)
        }
    }
}
#endif
