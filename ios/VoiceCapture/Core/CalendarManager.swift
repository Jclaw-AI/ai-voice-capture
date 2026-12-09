import Foundation
import EventKit

/// Adds to-dos / schedule items to the iOS Reminders app (with a due date when a time is known).
enum CalendarManager {
    private static let store = EKEventStore()

    /// Adds a reminder. `dueISO` is optional (ISO 8601). Returns whether it succeeded.
    static func addReminder(title: String, notes: String?, dueISO: String?) async -> Bool {
        let granted: Bool
        if #available(iOS 17.0, *) {
            granted = (try? await store.requestFullAccessToReminders()) ?? false
        } else {
            granted = await withCheckedContinuation { cont in
                store.requestAccess(to: .reminder) { ok, _ in cont.resume(returning: ok) }
            }
        }
        guard granted else { return false }

        let reminder = EKReminder(eventStore: store)
        reminder.title = title
        reminder.notes = notes
        reminder.calendar = store.defaultCalendarForNewReminders()
        if let iso = dueISO, let date = parseISO(iso) {
            reminder.dueDateComponents = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute], from: date)
            let alarm = EKAlarm(absoluteDate: date)
            reminder.addAlarm(alarm)
        }
        do { try store.save(reminder, commit: true); return true } catch { return false }
    }

    /// Adds a calendar event (used when an explicit time is known; defaults to 1 hour).
    static func addEvent(title: String, notes: String?, startISO: String) async -> Bool {
        let granted: Bool
        if #available(iOS 17.0, *) {
            granted = (try? await store.requestFullAccessToEvents()) ?? false
        } else {
            granted = await withCheckedContinuation { cont in
                store.requestAccess(to: .event) { ok, _ in cont.resume(returning: ok) }
            }
        }
        guard granted, let start = parseISO(startISO) else { return false }
        let event = EKEvent(eventStore: store)
        event.title = title
        event.notes = notes
        event.startDate = start
        event.endDate = start.addingTimeInterval(3600)
        event.calendar = store.defaultCalendarForNewEvents
        event.addAlarm(EKAlarm(relativeOffset: -600))
        do { try store.save(event, span: .thisEvent, commit: true); return true } catch { return false }
    }

    static func parseISO(_ s: String) -> Date? {
        let f1 = ISO8601DateFormatter()
        f1.formatOptions = [.withInternetDateTime]
        if let d = f1.date(from: s) { return d }
        // Local time without a time zone, e.g. 2026-05-30T15:00:00
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        for fmt in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd'T'HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd"] {
            df.dateFormat = fmt
            if let d = df.date(from: s) { return d }
        }
        return nil
    }
}
