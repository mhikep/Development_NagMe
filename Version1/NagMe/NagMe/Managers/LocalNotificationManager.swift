// LocalNotificationManager.swift
// Complete Local Notification System for NagMe
import SwiftUI
import UserNotifications
import CoreData

// MARK: - Local Notification Manager
class LocalNotificationManager: NSObject, ObservableObject {
    static let shared = LocalNotificationManager()
    
    @Published var overdueCount = 0
    @Published var hasNotificationPermission = false
    @Published var pendingNotifications: [UNNotificationRequest] = []
    
    // iOS limits us to 64 scheduled notifications
    private let maxNotifications = 64
    private let naggingSlots = 20 // Reserve slots for nagging
    
    override init() {
        super.init()
        UNUserNotificationCenter.current().delegate = self
        checkNotificationStatus()
        setupNotificationCategories()
    }
    
    // MARK: - Authorization
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(
            options: [.alert, .badge, .sound, .criticalAlert]
        ) { [weak self] granted, error in
            DispatchQueue.main.async {
                self?.hasNotificationPermission = granted
                if granted {
                    self?.refreshAllNotifications()
                }
            }
            
            if let error = error {
                print("Notification authorization error: \(error)")
            }
        }
    }
    
    func checkNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.hasNotificationPermission = settings.authorizationStatus == .authorized
            }
        }
    }
    
    // MARK: - Notification Categories (Action Buttons)
    func setupNotificationCategories() {
        // Complete action
        let completeAction = UNNotificationAction(
            identifier: "COMPLETE_ACTION",
            title: "✅ Complete",
            options: [.foreground]
        )
        
        // Snooze actions
        let snooze10Action = UNNotificationAction(
            identifier: "SNOOZE_10",
            title: "⏰ 10 min",
            options: []
        )
        
        let snooze60Action = UNNotificationAction(
            identifier: "SNOOZE_60",
            title: "⏰ 1 hour",
            options: []
        )
        
        let snoozeTomorrowAction = UNNotificationAction(
            identifier: "SNOOZE_TOMORROW",
            title: "📅 Tomorrow",
            options: []
        )
        
        // Create categories
        let reminderCategory = UNNotificationCategory(
            identifier: "REMINDER_CATEGORY",
            actions: [completeAction, snooze10Action, snooze60Action],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        
        let naggingCategory = UNNotificationCategory(
            identifier: "NAGGING_CATEGORY",
            actions: [completeAction, snooze10Action, snooze60Action, snoozeTomorrowAction],
            intentIdentifiers: [],
            options: [.customDismissAction, .hiddenPreviewsShowTitle]
        )
        
        UNUserNotificationCenter.current().setNotificationCategories([reminderCategory, naggingCategory])
    }
    
    // MARK: - Schedule Notifications
    func refreshAllNotifications() {
        // Cancel all existing notifications
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        
        // Get all pending reminders
        let repository = ReminderRepository()
        let reminders = repository.fetchPending()
        
        // Sort by priority and due date
        let sortedReminders = reminders.sorted { r1, r2 in
            // Overdue first
            if r1.isOverdue != r2.isOverdue {
                return r1.isOverdue
            }
            // Then by priority
            if r1.priority != r2.priority {
                return priorityValue(r1.priorityEnum) > priorityValue(r2.priorityEnum)
            }
            // Then by due date
            return r1.dueDate < r2.dueDate
        }
        
        var notificationCount = 0
        
        // Schedule notifications for each reminder
        for reminder in sortedReminders {
            if notificationCount >= maxNotifications - naggingSlots {
                break // Leave room for nagging notifications
            }
            
            // Schedule initial notification
            scheduleNotification(for: reminder)
            notificationCount += 1
            
            // Schedule nagging notifications if enabled
            if reminder.naggingEnabled && reminder.isOverdue {
                let naggingCount = scheduleNaggingNotifications(for: reminder, maxCount: min(5, naggingSlots))
                notificationCount += naggingCount
            }
        }
        
        updateOverdueCount()
        printScheduledNotifications()
    }
    
    func scheduleNotification(for reminder: Reminder) {
        let content = createNotificationContent(for: reminder)
        
        let trigger: UNNotificationTrigger
        
        if reminder.dueDate > Date() {
            // Future reminder - schedule for exact time
            let components = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: reminder.dueDate
            )
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        } else {
            // Overdue - notify immediately
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        }
        
        let request = UNNotificationRequest(
            identifier: reminder.id.uuidString,
            content: content,
            trigger: trigger
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error scheduling notification: \(error)")
            }
        }
    }
    
    func scheduleNaggingNotifications(for reminder: Reminder, maxCount: Int) -> Int {
        guard reminder.naggingEnabled else { return 0 }
        
        let interval = reminder.naggingIntensityEnum.interval
        var scheduledCount = 0
        
        // Calculate how many nagging notifications to schedule
        let naggingCount = min(maxCount, naggingIntensityCount(reminder.naggingIntensityEnum))
        
        for i in 1...naggingCount {
            let content = createNaggingContent(for: reminder, iteration: i)
            
            let trigger = UNTimeIntervalNotificationTrigger(
                timeInterval: interval * Double(i),
                repeats: false
            )
            
            let request = UNNotificationRequest(
                identifier: "\(reminder.id.uuidString)_nag_\(i)",
                content: content,
                trigger: trigger
            )
            
            UNUserNotificationCenter.current().add(request) { error in
                if let error = error {
                    print("Error scheduling nagging notification: \(error)")
                }
            }
            
            scheduledCount += 1
        }
        
        return scheduledCount
    }
    
    // MARK: - Notification Content Creation
    private func createNotificationContent(for reminder: Reminder) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        
        // Title based on priority
        switch reminder.priorityEnum {
        case .critical:
            content.title = "🚨 CRITICAL REMINDER"
        case .high:
            content.title = "⚠️ Important Reminder"
        case .medium:
            content.title = "📌 Reminder"
        case .low:
            content.title = "💭 Gentle Reminder"
        }
        
        content.body = reminder.title
        
        if let description = reminder.reminderDescription {
            content.subtitle = description
        }
        
        // Sound based on priority
        switch reminder.priorityEnum {
        case .critical, .high:
            content.sound = .defaultCritical
        default:
            content.sound = .default
        }
        
        content.badge = NSNumber(value: overdueCount + 1)
        content.categoryIdentifier = "REMINDER_CATEGORY"
        
        // User info for handling actions
        content.userInfo = [
            "reminderId": reminder.id.uuidString,
            "priority": reminder.priority,
            "category": reminder.category
        ]
        
        // Thread identifier for grouping
        content.threadIdentifier = reminder.category
        
        return content
    }
    
    private func createNaggingContent(for reminder: Reminder, iteration: Int) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        
        // Escalating titles based on iteration and intensity
        let titles = naggingTitles(for: reminder.naggingIntensityEnum)
        content.title = titles[min(iteration - 1, titles.count - 1)]
        
        content.body = reminder.title
        
        if let description = reminder.reminderDescription {
            content.subtitle = description
        }
        
        // Escalating sounds
        if reminder.naggingIntensityEnum == .relentless || iteration > 3 {
            content.sound = .defaultCritical
        } else {
            content.sound = .default
        }
        
        content.badge = NSNumber(value: overdueCount)
        content.categoryIdentifier = "NAGGING_CATEGORY"
        
        content.userInfo = [
            "reminderId": reminder.id.uuidString,
            "isNagging": true,
            "iteration": iteration
        ]
        
        // Critical alert for relentless mode (requires special entitlement)
        if reminder.naggingIntensityEnum == .relentless {
            content.interruptionLevel = .critical
        } else if reminder.naggingIntensityEnum == .aggressive {
            content.interruptionLevel = .timeSensitive
        }
        
        return content
    }
    
    // MARK: - Helper Methods
    private func naggingTitles(for intensity: Reminder.NaggingIntensity) -> [String] {
        switch intensity {
        case .gentle:
            return [
                "📌 Friendly Reminder",
                "💭 Just checking in...",
                "🕐 When you have a moment..."
            ]
        case .normal:
            return [
                "⏰ Reminder!",
                "📢 Don't forget!",
                "⚠️ Still pending...",
                "🔔 Action needed"
            ]
        case .aggressive:
            return [
                "⚠️ OVERDUE REMINDER",
                "🚨 NEEDS ATTENTION",
                "❗️ URGENT: Still not done!",
                "⏰ SERIOUSLY OVERDUE"
            ]
        case .relentless:
            return [
                "🚨🚨 CRITICAL OVERDUE 🚨🚨",
                "❌ MUST COMPLETE NOW ❌",
                "🔴 EXTREMELY URGENT 🔴",
                "⛔️ CANNOT DELAY FURTHER ⛔️"
            ]
        }
    }
    
    private func naggingIntensityCount(_ intensity: Reminder.NaggingIntensity) -> Int {
        switch intensity {
        case .gentle: return 3
        case .normal: return 5
        case .aggressive: return 8
        case .relentless: return 10
        }
    }
    
    private func priorityValue(_ priority: Reminder.Priority) -> Int {
        switch priority {
        case .critical: return 4
        case .high: return 3
        case .medium: return 2
        case .low: return 1
        }
    }
    
    func updateOverdueCount() {
        let repository = ReminderRepository()
        let overdueReminders = repository.fetchOverdue()
        DispatchQueue.main.async {
            self.overdueCount = overdueReminders.count
            UIApplication.shared.applicationIconBadgeNumber = overdueReminders.count
        }
    }
    
    // MARK: - Handle Notification Actions
    func handleNotificationAction(_ response: UNNotificationResponse) {
        guard let reminderId = response.notification.request.content.userInfo["reminderId"] as? String,
              let uuid = UUID(uuidString: reminderId) else { return }
        
        let repository = ReminderRepository()
        guard let reminder = repository.fetchById(uuid) else { return }
        
        switch response.actionIdentifier {
        case "COMPLETE_ACTION":
            reminder.complete()
            repository.update(reminder)
            cancelNotifications(for: reminder)
            
        case "SNOOZE_10":
            snoozeReminder(reminder, minutes: 10)
            
        case "SNOOZE_60":
            snoozeReminder(reminder, minutes: 60)
            
        case "SNOOZE_TOMORROW":
            snoozeReminder(reminder, minutes: 1440)
            
        case UNNotificationDefaultActionIdentifier:
            // User tapped the notification
            NotificationCenter.default.post(
                name: .openReminder,
                object: nil,
                userInfo: ["reminderId": uuid]
            )
            
        default:
            break
        }
        
        refreshAllNotifications()
    }
    
    private func snoozeReminder(_ reminder: Reminder, minutes: Int) {
        reminder.snooze(minutes: minutes)
        let repository = ReminderRepository()
        repository.update(reminder)
        
        // Cancel existing notifications
        cancelNotifications(for: reminder)
        
        // Schedule new notification for snoozed time
        scheduleNotification(for: reminder)
        
        // Reschedule nagging if needed
        if reminder.naggingEnabled {
            _ = scheduleNaggingNotifications(for: reminder, maxCount: 5)
        }
    }
    
    func cancelNotifications(for reminder: Reminder) {
        var identifiers = [reminder.id.uuidString]
        
        // Add nagging notification identifiers
        for i in 1...10 {
            identifiers.append("\(reminder.id.uuidString)_nag_\(i)")
        }
        
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers)
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers)
    }
    
    // MARK: - Debug Helpers
    func printScheduledNotifications() {
        UNUserNotificationCenter.current().getPendingNotificationRequests { requests in
            print("\n📅 Scheduled Notifications: \(requests.count)/\(self.maxNotifications)")
            for request in requests.prefix(10) {
                print("  - \(request.identifier): \(request.content.title)")
            }
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate
extension LocalNotificationManager: UNUserNotificationCenterDelegate {
    // Handle notifications when app is in foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show notification even when app is in foreground
        completionHandler([.banner, .sound, .badge])
    }
    
    // Handle notification actions
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        handleNotificationAction(response)
        completionHandler()
    }
}

// MARK: - Notification Names
extension Notification.Name {
    static let openReminder = Notification.Name("openReminder")
    static let refreshReminders = Notification.Name("refreshReminders")
}

// MARK: - App Integration
// Modified NagMeApp.swift for Local Notifications
import SwiftUI
import CoreData

@main
struct NagMeApp: App {
    let persistenceController = PersistenceController.shared
    @StateObject private var notificationManager = LocalNotificationManager.shared
    @Environment(\.scenePhase) private var scenePhase
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
                .environmentObject(notificationManager)
                .onAppear {
                    notificationManager.requestAuthorization()
                }
                .onChange(of: scenePhase) { newPhase in
                    switch newPhase {
                    case .active:
                        // App became active
                        notificationManager.refreshAllNotifications()
                        notificationManager.updateOverdueCount()
                        
                    case .inactive:
                        // App is transitioning
                        break
                        
                    case .background:
                        // App went to background - refresh notifications
                        notificationManager.refreshAllNotifications()
                        
                    @unknown default:
                        break
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: .refreshReminders)) { _ in
                    notificationManager.refreshAllNotifications()
                }
        }
    }
}

// MARK: - Background Task Scheduler (iOS 13+)
import BackgroundTasks

extension LocalNotificationManager {
    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: "com.nagme.refresh")
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60) // 15 minutes
        
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("Could not schedule app refresh: \(error)")
        }
    }
    
    func handleBackgroundRefresh(task: BGAppRefreshTask) {
        // Schedule next refresh
        scheduleBackgroundRefresh()
        
        // Refresh notifications
        refreshAllNotifications()
        
        // Mark task as complete
        task.setTaskCompleted(success: true)
    }
}

// MARK: - Smart Scheduling Algorithm
extension LocalNotificationManager {
    func optimizeNotificationSchedule() {
        // Get user's quiet hours
        let quietHoursEnabled = UserDefaults.standard.bool(forKey: "quietHoursEnabled")
        let quietStart = UserDefaults.standard.string(forKey: "quietHoursStart") ?? "22:00"
        let quietEnd = UserDefaults.standard.string(forKey: "quietHoursEnd") ?? "07:00"
        
        if quietHoursEnabled {
            // Reschedule notifications outside quiet hours
            UNUserNotificationCenter.current().getPendingNotificationRequests { [weak self] requests in
                for request in requests {
                    if let trigger = request.trigger as? UNCalendarNotificationTrigger,
                       let date = trigger.nextTriggerDate() {
                        
                        if self?.isInQuietHours(date, start: quietStart, end: quietEnd) == true {
                            // Reschedule to after quiet hours
                            self?.rescheduleAfterQuietHours(request, quietEnd: quietEnd)
                        }
                    }
                }
            }
        }
    }
    
    private func isInQuietHours(_ date: Date, start: String, end: String) -> Bool {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        
        guard let startTime = formatter.date(from: start),
              let endTime = formatter.date(from: end) else { return false }
        
        let calendar = Calendar.current
        let components = calendar.dateComponents([.hour, .minute], from: date)
        guard let checkTime = calendar.date(from: components) else { return false }
        
        if startTime <= endTime {
            return checkTime >= startTime && checkTime < endTime
        } else {
            // Spans midnight
            return checkTime >= startTime || checkTime < endTime
        }
    }
    
    private func rescheduleAfterQuietHours(_ request: UNNotificationRequest, quietEnd: String) {
        // Implementation to reschedule notification after quiet hours
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [request.identifier]
        )
        
        // Create new notification scheduled after quiet hours
        // ... implementation
    }
}

// MARK: - Widget Extension Support (Optional)
// Create a shared container for widget data
extension LocalNotificationManager {
    func updateWidgetData() {
        let repository = ReminderRepository()
        let upcomingReminders = repository.fetchPending()
            .filter { !$0.isOverdue }
            .prefix(5)
            .map { reminder in
                [
                    "id": reminder.id.uuidString,
                    "title": reminder.title,
                    "dueDate": ISO8601DateFormatter().string(from: reminder.dueDate),
                    "priority": reminder.priority
                ]
            }
        
        // Save to shared container for widget
        if let sharedDefaults = UserDefaults(suiteName: "group.com.yourcompany.nagme") {
            sharedDefaults.set(upcomingReminders, forKey: "upcomingReminders")
            sharedDefaults.set(overdueCount, forKey: "overdueCount")
        }
    }
}

