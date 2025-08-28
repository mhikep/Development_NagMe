//
//  NagMe
//
//  Created by Michael Perez on 8/23/25.
//
// ContentView.swift - Main Navigation
import SwiftUI

struct ContentView: View {
    @StateObject private var notificationManager = NotificationManager.shared
    @State private var selectedTab = 0
    
    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "house.fill")
                }
                .tag(0)
                .badge(notificationManager.overdueCount)
            
            CalendarView()
                .tabItem {
                    Label("Calendar", systemImage: "calendar")
                }
                .tag(1)
            
            AnalyticsView()
                .tabItem {
                    Label("Analytics", systemImage: "chart.bar.fill")
                }
                .tag(2)
            
            SettingsView()
                .tabItem {
                    Label("Settings", systemImage: "gearshape.fill")
                }
                .tag(3)
        }
        .onAppear {
            notificationManager.requestAuthorization()
            notificationManager.setupNotificationCategories()
        }
    }
}

// MARK: - Notification Manager
class NotificationManager: NSObject, ObservableObject {
    static let shared = NotificationManager()
    
    @Published var overdueCount = 0
    @Published var hasNotificationPermission = false
    
    override init() {
        super.init()
        checkNotificationStatus()
    }
    
    func requestAuthorization() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .badge, .sound]) { granted, error in
            DispatchQueue.main.async {
                self.hasNotificationPermission = granted
                if granted {
                    UIApplication.shared.registerForRemoteNotifications()
                }
            }
        }
    }
    
    func checkNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            DispatchQueue.main.async {
                self.hasNotificationPermission = settings.authorizationStatus == .authorized
            }
        }
    }
    
    func setupNotificationCategories() {
        // Complete action
        let completeAction = UNNotificationAction(
            identifier: "COMPLETE_ACTION",
            title: "Mark Complete",
            options: [.foreground]
        )
        
        // Snooze actions
        let snooze10Action = UNNotificationAction(
            identifier: "SNOOZE_10",
            title: "Snooze 10 min",
            options: []
        )
        
        let snooze60Action = UNNotificationAction(
            identifier: "SNOOZE_60",
            title: "Snooze 1 hour",
            options: []
        )
        
        let snoozeTomorrowAction = UNNotificationAction(
            identifier: "SNOOZE_TOMORROW",
            title: "Tomorrow",
            options: []
        )
        
        // Create category
        let reminderCategory = UNNotificationCategory(
            identifier: "REMINDER_CATEGORY",
            actions: [completeAction, snooze10Action, snooze60Action, snoozeTomorrowAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        
        UNUserNotificationCenter.current().setNotificationCategories([reminderCategory])
    }
    
    func scheduleNaggingNotification(for reminder: Reminder) {
        guard reminder.naggingEnabled else { return }
        
        let content = UNMutableNotificationContent()
        content.title = "⚠️ Overdue Reminder!"
        content.body = reminder.title
        content.sound = .default
        content.badge = NSNumber(value: overdueCount)
        content.categoryIdentifier = "REMINDER_CATEGORY"
        content.userInfo = [
            "reminderId": reminder.id.uuidString,
            "intensity": reminder.naggingIntensity
        ]
        
        // Add subtitle with description if available
        if let description = reminder.reminderDescription {
            content.subtitle = description
        }
        
        // Set criticality based on priority
        if reminder.priorityEnum == .critical {
            content.interruptionLevel = .critical
            if #available(iOS 15.0, *) {
                content.relevanceScore = 1.0
            }
        } else if reminder.priorityEnum == .high {
            content.interruptionLevel = .timeSensitive
            if #available(iOS 15.0, *) {
                content.relevanceScore = 0.8
            }
        }
        
        // Create trigger based on intensity
        let interval = reminder.naggingIntensityEnum.interval
        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: interval,
            repeats: true
        )
        
        let request = UNNotificationRequest(
            identifier: "nagging_\(reminder.id.uuidString)",
            content: content,
            trigger: trigger
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Error scheduling nagging notification: \(error)")
            }
        }
    }
    
    func cancelNaggingNotification(for reminderId: UUID) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["nagging_\(reminderId.uuidString)"]
        )
    }
    
    func handleNotificationResponse(_ response: UNNotificationResponse) {
        guard let reminderId = response.notification.request.content.userInfo["reminderId"] as? String,
              let uuid = UUID(uuidString: reminderId) else { return }
        
        let context = PersistenceController.shared.container.viewContext
        let request = Reminder.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", uuid as CVarArg)
        
        guard let reminder = try? context.fetch(request).first else { return }
        
        switch response.actionIdentifier {
        case "COMPLETE_ACTION":
            reminder.complete()
            cancelNaggingNotification(for: uuid)
            
        case "SNOOZE_10":
            reminder.snooze(minutes: 10)
            
        case "SNOOZE_60":
            reminder.snooze(minutes: 60)
            
        case "SNOOZE_TOMORROW":
            reminder.snooze(minutes: 1440)
            
        default:
            break
        }
        
        try? context.save()
        updateOverdueCount()
    }
    
    func updateOverdueCount() {
        let context = PersistenceController.shared.container.viewContext
        let request = Reminder.fetchRequest()
        request.predicate = NSPredicate(
            format: "status == %@ AND dueDate < %@",
            Reminder.Status.pending.rawValue,
            Date() as NSDate
        )
        
        do {
            let count = try context.count(for: request)
            DispatchQueue.main.async {
                self.overdueCount = count
                UIApplication.shared.applicationIconBadgeNumber = count
            }
        } catch {
            print("Error counting overdue reminders: \(error)")
        }
    }
}

// MARK: - Calendar View
struct CalendarView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Reminder.dueDate, ascending: true)],
        animation: .default
    ) private var reminders: FetchedResults<Reminder>
    
    @State private var selectedDate = Date()
    @State private var showingDayDetail = false
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Month view
                    CalendarMonthView(
                        selectedDate: $selectedDate,
                        reminders: Array(reminders),
                        onDateSelected: { date in
                            selectedDate = date
                            showingDayDetail = true
                        }
                    )
                    
                    // Today's reminders
                    if !todayReminders.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Label("Today's Reminders", systemImage: "calendar.badge.clock")
                                .font(.headline)
                                .padding(.horizontal)
                            
                            ForEach(todayReminders) { reminder in
                                ReminderCardView(
                                    reminder: reminder,
                                    onComplete: {
                                        reminder.complete()
                                        try? viewContext.save()
                                    },
                                    onSnooze: { minutes in
                                        reminder.snooze(minutes: minutes)
                                        try? viewContext.save()
                                    },
                                    onDelete: {
                                        viewContext.delete(reminder)
                                        try? viewContext.save()
                                    }
                                )
                                .padding(.horizontal)
                            }
                        }
                    }
                }
                .padding(.vertical)
            }
            .navigationTitle("Calendar")
            .sheet(isPresented: $showingDayDetail) {
                DayDetailView(date: selectedDate, reminders: remindersForDate(selectedDate))
            }
        }
    }
    
    private var todayReminders: [Reminder] {
        reminders.filter { Calendar.current.isDateInToday($0.dueDate) }
    }
    
    private func remindersForDate(_ date: Date) -> [Reminder] {
        reminders.filter {
            Calendar.current.isDate($0.dueDate, inSameDayAs: date)
        }
    }
}

// MARK: - Analytics View
struct AnalyticsView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @FetchRequest(
        sortDescriptors: [NSSortDescriptor(keyPath: \Reminder.createdDate, ascending: false)]
    ) private var reminders: FetchedResults<Reminder>
    
    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 20) {
                    // Statistics Cards
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
                        StatisticsCard(
                            title: "Completion Rate",
                            value: "\(completionRate)%",
                            icon: "percent",
                            color: .green,
                            trend: .up
                        )
                        
                        StatisticsCard(
                            title: "Total Created",
                            value: "\(reminders.count)",
                            icon: "plus.circle.fill",
                            color: .blue,
                            trend: .neutral
                        )
                        
                        StatisticsCard(
                            title: "Avg Snoozes",
                            value: String(format: "%.1f", averageSnoozes),
                            icon: "clock.arrow.circlepath",
                            color: .orange,
                            trend: .down
                        )
                        
                        StatisticsCard(
                            title: "On Time",
                            value: "\(onTimePercentage)%",
                            icon: "checkmark.seal.fill",
                            color: .purple,
                            trend: .up
                        )
                    }
                    .padding(.horizontal)
                    
                    // Category Breakdown
                    VStack(alignment: .leading, spacing: 12) {
                        Text("By Category")
                            .font(.headline)
                            .padding(.horizontal)
                        
                        ForEach(categoryBreakdown, id: \.category) { item in
                            HStack {
                                Text("\(item.category.icon) \(item.category.rawValue.capitalized)")
                                    .font(.subheadline)
                                Spacer()
                                Text("\(item.count)")
                                    .font(.subheadline)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal)
                            .padding(.vertical, 8)
                            .background(item.category.color.opacity(0.1))
                            .cornerRadius(8)
                            .padding(.horizontal)
                        }
                    }
                    
                    // Priority Distribution
                    VStack(alignment: .leading, spacing: 12) {
                        Text("By Priority")
                            .font(.headline)
                            .padding(.horizontal)
                        
                        ForEach(priorityBreakdown, id: \.priority) { item in
                            HStack {
                                Text("\(item.priority.icon) \(item.priority.rawValue.capitalized)")
                                Spacer()
                                ProgressView(value: Double(item.count), total: Double(reminders.count))
                                    .tint(item.priority.color)
                                Text("\(item.count)")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.horizontal)
                        }
                    }
                }
                .padding(.vertical)
            }
            .navigationTitle("Analytics")
        }
    }
    
    private var completionRate: Int {
        guard !reminders.isEmpty else { return 0 }
        let completed = reminders.filter { $0.statusEnum == .completed }.count
        return Int((Double(completed) / Double(reminders.count)) * 100)
    }
    
    private var averageSnoozes: Double {
        guard !reminders.isEmpty else { return 0 }
        let totalSnoozes = reminders.reduce(0) { $0 + Int($1.snoozeCount) }
        return Double(totalSnoozes) / Double(reminders.count)
    }
    
    private var onTimePercentage: Int {
        let completed = reminders.filter { $0.statusEnum == .completed }
        guard !completed.isEmpty else { return 0 }
        let onTime = completed.filter { reminder in
            guard let completedAt = reminder.completedAt else { return false }
            return completedAt <= reminder.dueDate
        }.count
        return Int((Double(onTime) / Double(completed.count)) * 100)
    }
    
    private var categoryBreakdown: [(category: Reminder.Category, count: Int)] {
        var breakdown: [Reminder.Category: Int] = [:]
        for reminder in reminders {
            breakdown[reminder.categoryEnum, default: 0] += 1
        }
        return breakdown.map { ($0.key, $0.value) }
            .sorted { $0.count > $1.count }
    }
    
    private var priorityBreakdown: [(priority: Reminder.Priority, count: Int)] {
        var breakdown: [Reminder.Priority: Int] = [:]
        for reminder in reminders {
            breakdown[reminder.priorityEnum, default: 0] += 1
        }
        return breakdown.map { ($0.key, $0.value) }
            .sorted { $0.priority.rawValue < $1.priority.rawValue }
    }
}

// MARK: - Settings View
struct SettingsView: View {
    @AppStorage("naggingEnabled") private var naggingEnabled = true
    @AppStorage("naggingInterval") private var naggingInterval = 5
    @AppStorage("soundEnabled") private var soundEnabled = true
    @AppStorage("defaultNotificationTime") private var defaultNotificationTime = "09:00"
    @AppStorage("quietHoursEnabled") private var quietHoursEnabled = false
    @AppStorage("quietHoursStart") private var quietHoursStart = "22:00"
    @AppStorage("quietHoursEnd") private var quietHoursEnd = "07:00"
    
    @State private var showingExportAlert = false
    @State private var showingDeleteAlert = false
    
    var body: some View {
        NavigationView {
            Form {
                // Nagging Settings
                Section {
                    Toggle("Enable Nagging", isOn: $naggingEnabled)
                    
                    if naggingEnabled {
                        Picker("Nagging Interval", selection: $naggingInterval) {
                            Text("Every 1 minute").tag(1)
                            Text("Every 5 minutes").tag(5)
                            Text("Every 10 minutes").tag(10)
                            Text("Every 30 minutes").tag(30)
                            Text("Every hour").tag(60)
                        }
                    }
                } header: {
                    Label("Nagging Reminders", systemImage: "bell.badge.fill")
                } footer: {
                    Text("Show persistent alerts until reminders are completed")
                }
                
                // Notification Settings
                Section {
                    Toggle("Sound Notifications", isOn: $soundEnabled)
                    
                    HStack {
                        Text("Default Time")
                        Spacer()
                        Text(defaultNotificationTime)
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Label("Notifications", systemImage: "app.badge")
                }
                
                // Quiet Hours
                Section {
                    Toggle("Enable Quiet Hours", isOn: $quietHoursEnabled)
                    
                    if quietHoursEnabled {
                        HStack {
                            Text("Start")
                            Spacer()
                            Text(quietHoursStart)
                                .foregroundColor(.secondary)
                        }
                        
                        HStack {
                            Text("End")
                            Spacer()
                            Text(quietHoursEnd)
                                .foregroundColor(.secondary)
                        }
                    }
                } header: {
                    Label("Quiet Hours", systemImage: "moon.fill")
                } footer: {
                    Text("Pause all nagging alerts during specified hours")
                }
                
                // Data Management
                Section {
                    Button(action: { showingExportAlert = true }) {
                        Label("Export All Data", systemImage: "square.and.arrow.up")
                    }
                    
                    Button(role: .destructive, action: { showingDeleteAlert = true }) {
                        Label("Clear All Data", systemImage: "trash")
                    }
                } header: {
                    Label("Data Management", systemImage: "externaldrive")
                }
                
                // About
                Section {
                    HStack {
                        Text("Version")
                        Spacer()
                        Text("1.0.0")
                            .foregroundColor(.secondary)
                    }
                    
                    HStack {
                        Text("Build")
                        Spacer()
                        Text("iOS Native")
                            .foregroundColor(.secondary)
                    }
                } header: {
                    Label("About", systemImage: "info.circle")
                }
            }
            .navigationTitle("Settings")
            .alert("Export Data", isPresented: $showingExportAlert) {
                Button("Export", role: .destructive) { exportData() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This will export all your reminders to a JSON file")
            }
            .alert("Clear All Data", isPresented: $showingDeleteAlert) {
                Button("Delete All", role: .destructive) { clearAllData() }
                Button("Cancel", role: .cancel) { }
            } message: {
                Text("This will permanently delete all your reminders. This action cannot be undone.")
            }
        }
    }
    
    private func exportData() {
        // Implement data export
    }
    
    private func clearAllData() {
        // Implement data clearing
    }
}

// MARK: - Supporting Views
struct StatisticsCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    let trend: Trend
    
    enum Trend {
        case up, down, neutral
        
        var icon: String {
            switch self {
            case .up: return "arrow.up.right"
            case .down: return "arrow.down.right"
            case .neutral: return "minus"
            }
        }
        
        var color: Color {
            switch self {
            case .up: return .green
            case .down: return .red
            case .neutral: return .gray
            }
        }
    }
    
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundColor(color)
                Spacer()
                Image(systemName: trend.icon)
                    .font(.caption)
                    .foregroundColor(trend.color)
            }
            
            Text(value)
                .font(.title)
                .fontWeight(.bold)
            
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding()
        .background(color.opacity(0.1))
        .cornerRadius(12)
    }
}

struct CalendarMonthView: View {
    @Binding var selectedDate: Date
    let reminders: [Reminder]
    let onDateSelected: (Date) -> Void
    
    var body: some View {
        // Implement calendar month view
        VStack {
            Text("Calendar implementation here")
                .padding()
        }
    }
}

struct DayDetailView: View {
    let date: Date
    let reminders: [Reminder]
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationView {
            List(reminders) { reminder in
                VStack(alignment: .leading) {
                    Text(reminder.title)
                        .font(.headline)
                    if let description = reminder.reminderDescription {
                        Text(description)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
            .navigationTitle(date.formatted(date: .abbreviated, time: .omitted))
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}
