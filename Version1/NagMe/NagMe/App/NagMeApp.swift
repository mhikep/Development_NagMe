//
//  NagMeApp.swift
//  NagMe
//
//  Created by Michael Perez on 8/23/25.
//
// NagMeApp.swift - Main App File
import SwiftUI
import UserNotifications
import CoreData

@main
struct NagMeApp: App {
    let persistenceController = PersistenceController.shared
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(\.managedObjectContext, persistenceController.container.viewContext)
        }
    }
}

// MARK: - App Delegate for Push Notifications
class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        requestNotificationPermissions()
        return true
    }
    
    func requestNotificationPermissions() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, error in
            if granted {
                DispatchQueue.main.async {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }
        }
    }
    
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .badge])
    }
}

// MARK: - Core Data Stack
class PersistenceController {
    static let shared = PersistenceController()
    
    let container: NSPersistentContainer
    
    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "NagMe")
        
        if inMemory {
            container.persistentStoreDescriptions.first!.url = URL(fileURLWithPath: "/dev/null")
        }
        
        container.loadPersistentStores { (storeDescription, error) in
            if let error = error as NSError? {
                fatalError("Unresolved error \(error), \(error.userInfo)")
            }
        }
    }
    
    func save() {
        let context = container.viewContext
        
        if context.hasChanges {
            do {
                try context.save()
            } catch {
                let nsError = error as NSError
                fatalError("Unresolved error \(nsError), \(nsError.userInfo)")
            }
        }
    }
}

// MARK: - Data Models

// Reminder Model
import Foundation
import CoreData

extension Reminder {
    enum Priority: String, CaseIterable {
        case low = "low"
        case medium = "medium"
        case high = "high"
        case critical = "critical"
        
        var color: Color {
            switch self {
            case .low: return .blue
            case .medium: return .yellow
            case .high: return .orange
            case .critical: return .red
            }
        }
        
        var icon: String {
            switch self {
            case .low: return "🔵"
            case .medium: return "🟡"
            case .high: return "🟠"
            case .critical: return "🔴"
            }
        }
    }
    
    enum Category: String, CaseIterable {
        case work = "work"
        case personal = "personal"
        case health = "health"
        case shopping = "shopping"
        case family = "family"
        case finance = "finance"
        case travel = "travel"
        case education = "education"
        case other = "other"
        
        var icon: String {
            switch self {
            case .work: return "💼"
            case .personal: return "👤"
            case .health: return "🏥"
            case .shopping: return "🛍️"
            case .family: return "👨‍👩‍👧‍👦"
            case .finance: return "💰"
            case .travel: return "✈️"
            case .education: return "🎓"
            case .other: return "📌"
            }
        }
    }
    
    enum Status: String {
        case pending = "pending"
        case completed = "completed"
    }
    
    enum NaggingIntensity: String, CaseIterable {
        case gentle = "gentle"
        case normal = "normal"
        case aggressive = "aggressive"
        case relentless = "relentless"
        
        var interval: TimeInterval {
            switch self {
            case .gentle: return 1800 // 30 minutes
            case .normal: return 600  // 10 minutes
            case .aggressive: return 300 // 5 minutes
            case .relentless: return 120 // 2 minutes
            }
        }
    }
    
    enum RecurrenceType: String, CaseIterable {
        case none = "none"
        case daily = "daily"
        case weekly = "weekly"
        case monthly = "monthly"
        case yearly = "yearly"
        case weekdays = "weekdays"
        case weekends = "weekends"
        case custom = "custom"
    }
}

// Core Data Model Extension
@objc(Reminder)
public class Reminder: NSManagedObject {
    
}

extension Reminder {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<Reminder> {
        return NSFetchRequest<Reminder>(entityName: "Reminder")
    }
    
    @NSManaged public var id: UUID
    @NSManaged public var title: String
    @NSManaged public var reminderDescription: String?
    @NSManaged public var dueDate: Date
    @NSManaged public var priority: String
    @NSManaged public var category: String
    @NSManaged public var status: String
    @NSManaged public var naggingEnabled: Bool
    @NSManaged public var naggingIntensity: String
    @NSManaged public var location: String?
    @NSManaged public var recurrence: String
    @NSManaged public var recurrenceCustom: Data? // JSON encoded custom recurrence
    @NSManaged public var tags: [String]?
    @NSManaged public var snoozeCount: Int16
    @NSManaged public var subtasks: Data? // JSON encoded subtasks
    @NSManaged public var delegatedToEmail: String?
    @NSManaged public var createdBy: String
    @NSManaged public var createdDate: Date
    @NSManaged public var updatedDate: Date
    @NSManaged public var completedAt: Date?
    
    // Computed properties for enums
    var priorityEnum: Priority {
        get { Priority(rawValue: priority) ?? .medium }
        set { priority = newValue.rawValue }
    }
    
    var categoryEnum: Category {
        get { Category(rawValue: category) ?? .personal }
        set { category = newValue.rawValue }
    }
    
    var statusEnum: Status {
        get { Status(rawValue: status) ?? .pending }
        set { status = newValue.rawValue }
    }
    
    var naggingIntensityEnum: NaggingIntensity {
        get { NaggingIntensity(rawValue: naggingIntensity) ?? .normal }
        set { naggingIntensity = newValue.rawValue }
    }
    
    var recurrenceEnum: RecurrenceType {
        get { RecurrenceType(rawValue: recurrence) ?? .none }
        set { recurrence = newValue.rawValue }
    }
    
    var isOverdue: Bool {
        statusEnum == .pending && dueDate < Date()
    }
    
    // Helper methods
    func scheduleNotification() {
        guard naggingEnabled else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "Reminder: \(title)"
        content.body = reminderDescription ?? "Time to complete your task!"
        content.sound = .default
        content.badge = 1
        content.categoryIdentifier = "REMINDER"
        content.userInfo = ["reminderId": id.uuidString]
        
        // Add action buttons
        content.categoryIdentifier = "REMINDER_CATEGORY"
        
        let trigger: UNNotificationTrigger
        
        if dueDate > Date() {
            // Schedule for future
            let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: dueDate)
            trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        } else if isOverdue {
            // Schedule repeating notification based on intensity
            trigger = UNTimeIntervalNotificationTrigger(timeInterval: naggingIntensityEnum.interval, repeats: true)
        } else {
            return
        }
        
        let request = UNNotificationRequest(identifier: id.uuidString, content: content, trigger: trigger)
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error scheduling notification: \(error)")
            }
        }
    }
    
    func cancelNotification() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id.uuidString])
    }
    
    func complete() {
        statusEnum = .completed
        completedAt = Date()
        cancelNotification()
    }
    
    func snooze(minutes: Int) {
        dueDate = Date().addingTimeInterval(TimeInterval(minutes * 60))
        snoozeCount += 1
        scheduleNotification()
    }
}

// MARK: - User Model
@objc(User)
public class User: NSManagedObject {
    
}

extension User {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<User> {
        return NSFetchRequest<User>(entityName: "User")
    }
    
    @NSManaged public var id: UUID
    @NSManaged public var email: String
    @NSManaged public var fullName: String?
    @NSManaged public var quietHoursEnabled: Bool
    @NSManaged public var quietHoursStart: String?
    @NSManaged public var quietHoursEnd: String?
    @NSManaged public var createdDate: Date
    @NSManaged public var updatedDate: Date
    
    var isInQuietHours: Bool {
        guard quietHoursEnabled,
              let startTime = quietHoursStart,
              let endTime = quietHoursEnd else { return false }
        
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        
        guard let start = formatter.date(from: startTime),
              let end = formatter.date(from: endTime) else { return false }
        
        let now = Date()
        let calendar = Calendar.current
        let nowComponents = calendar.dateComponents([.hour, .minute], from: now)
        
        guard let nowTime = calendar.date(from: nowComponents) else { return false }
        
        if start <= end {
            return nowTime >= start && nowTime < end
        } else {
            // Spans midnight
            return nowTime >= start || nowTime < end
        }
    }
}

// MARK: - TeamConnection Model
@objc(TeamConnection)
public class TeamConnection: NSManagedObject {
    
}

extension TeamConnection {
    @nonobjc public class func fetchRequest() -> NSFetchRequest<TeamConnection> {
        return NSFetchRequest<TeamConnection>(entityName: "TeamConnection")
    }
    
    @NSManaged public var id: UUID
    @NSManaged public var requesterEmail: String
    @NSManaged public var requesteeEmail: String
    @NSManaged public var status: String
    @NSManaged public var message: String?
    @NSManaged public var createdDate: Date
    @NSManaged public var updatedDate: Date
    
    enum ConnectionStatus: String {
        case pending = "pending"
        case accepted = "accepted"
        case rejected = "rejected"
    }
    
    var statusEnum: ConnectionStatus {
        get { ConnectionStatus(rawValue: status) ?? .pending }
        set { status = newValue.rawValue }
    }
}

// MARK: - Subtask Model (for JSON encoding)
struct Subtask: Codable {
    let title: String
    var completed: Bool
}

// MARK: - Custom Recurrence Model (for JSON encoding)
struct CustomRecurrence: Codable {
    let type: String // days, weeks, months
    let interval: Int
    let daysOfWeek: [Int]?
    let endDate: Date?
}

// MARK: - Repository Pattern for Data Access
class ReminderRepository {
    private let context: NSManagedObjectContext
    
    init(context: NSManagedObjectContext = PersistenceController.shared.container.viewContext) {
        self.context = context
    }
    
    func create(title: String, description: String?, dueDate: Date, priority: Reminder.Priority, category: Reminder.Category, naggingEnabled: Bool = true, naggingIntensity: Reminder.NaggingIntensity = .normal) -> Reminder {
        let reminder = Reminder(context: context)
        reminder.id = UUID()
        reminder.title = title
        reminder.reminderDescription = description
        reminder.dueDate = dueDate
        reminder.priorityEnum = priority
        reminder.categoryEnum = category
        reminder.statusEnum = .pending
        reminder.naggingEnabled = naggingEnabled
        reminder.naggingIntensityEnum = naggingIntensity
        reminder.recurrenceEnum = .none
        reminder.snoozeCount = 0
        reminder.createdDate = Date()
        reminder.updatedDate = Date()
        reminder.createdBy = UserDefaults.standard.string(forKey: "userEmail") ?? "unknown"
        
        do {
            try context.save()
            reminder.scheduleNotification()
        } catch {
            print("Error saving reminder: \(error)")
        }
        
        return reminder
    }
    
    func fetchAll() -> [Reminder] {
        let request = Reminder.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Reminder.dueDate, ascending: true)]
        
        do {
            return try context.fetch(request)
        } catch {
            print("Error fetching reminders: \(error)")
            return []
        }
    }
    
    func fetchPending() -> [Reminder] {
        let request = Reminder.fetchRequest()
        request.predicate = NSPredicate(format: "status == %@", Reminder.Status.pending.rawValue)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Reminder.dueDate, ascending: true)]
        
        do {
            return try context.fetch(request)
        } catch {
            print("Error fetching pending reminders: \(error)")
            return []
        }
    }
    
    func fetchOverdue() -> [Reminder] {
        let request = Reminder.fetchRequest()
        request.predicate = NSPredicate(format: "status == %@ AND dueDate < %@",
                                       Reminder.Status.pending.rawValue,
                                       Date() as NSDate)
        request.sortDescriptors = [NSSortDescriptor(keyPath: \Reminder.dueDate, ascending: false)]
        
        do {
            return try context.fetch(request)
        } catch {
            print("Error fetching overdue reminders: \(error)")
            return []
        }
    }
    
    func update(_ reminder: Reminder) {
        reminder.updatedDate = Date()
        do {
            try context.save()
            reminder.scheduleNotification()
        } catch {
            print("Error updating reminder: \(error)")
        }
    }
    
    func delete(_ reminder: Reminder) {
        reminder.cancelNotification()
        context.delete(reminder)
        do {
            try context.save()
        } catch {
            print("Error deleting reminder: \(error)")
        }
    }
}
