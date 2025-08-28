//
//  NagMe
//
//  Created by Michael Perez on 8/23/25.
//
// DashboardView.swift
import SwiftUI
import CoreData

struct DashboardView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @StateObject private var viewModel = DashboardViewModel()
    @State private var selectedFilter: FilterType = .all
    @State private var showingCreateReminder = false
    @State private var searchText = ""
    @State private var activeNaggingAlert: Reminder?
    
    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                // Quick Stats
                QuickStatsView(stats: viewModel.stats)
                    .padding(.horizontal)
                    .padding(.top)
                
                // Filter Tabs
                FilterTabsView(selectedFilter: $selectedFilter, stats: viewModel.stats)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                
                // Reminders List
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(filteredReminders) { reminder in
                            ReminderCardView(
                                reminder: reminder,
                                onComplete: { viewModel.completeReminder(reminder) },
                                onSnooze: { minutes in viewModel.snoozeReminder(reminder, minutes: minutes) },
                                onDelete: { viewModel.deleteReminder(reminder) }
                            )
                            .padding(.horizontal)
                        }
                    }
                    .padding(.vertical)
                }
                
                // Floating Action Button
                .overlay(alignment: .bottomTrailing) {
                    Button(action: { showingCreateReminder = true }) {
                        Image(systemName: "plus")
                            .font(.title2)
                            .foregroundColor(.white)
                            .frame(width: 56, height: 56)
                            .background(
                                LinearGradient(
                                    colors: [Color.orange, Color.yellow],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .clipShape(Circle())
                            .shadow(radius: 4)
                    }
                    .padding()
                }
            }
            .navigationTitle("NagMe")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, prompt: "Search reminders...")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(destination: CalendarView()) {
                        Image(systemName: "calendar")
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink(destination: SettingsView()) {
                        Image(systemName: "gearshape")
                    }
                }
            }
            .sheet(isPresented: $showingCreateReminder) {
                CreateReminderView()
            }
            .sheet(item: $activeNaggingAlert) { reminder in
                NaggingAlertView(reminder: reminder)
            }
        }
        .onAppear {
            viewModel.loadReminders()
            checkForNaggingAlerts()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            viewModel.loadReminders()
            checkForNaggingAlerts()
        }
    }
    
    private var filteredReminders: [Reminder] {
        viewModel.reminders
            .filter { reminder in
                switch selectedFilter {
                case .all:
                    return true
                case .pending:
                    return reminder.statusEnum == .pending
                case .completed:
                    return reminder.statusEnum == .completed
                case .overdue:
                    return reminder.isOverdue
                }
            }
            .filter { reminder in
                searchText.isEmpty ||
                reminder.title.localizedCaseInsensitiveContains(searchText) ||
                (reminder.reminderDescription ?? "").localizedCaseInsensitiveContains(searchText)
            }
    }
    
    private func checkForNaggingAlerts() {
        if let overdueReminder = viewModel.reminders.first(where: { $0.isOverdue && $0.naggingEnabled }) {
            activeNaggingAlert = overdueReminder
        }
    }
}

// MARK: - Dashboard View Model
class DashboardViewModel: ObservableObject {
    @Published var reminders: [Reminder] = []
    @Published var stats = ReminderStats()
    
    private let repository = ReminderRepository()
    private var naggingTimer: Timer?
    
    init() {
        loadReminders()
        startNaggingTimer()
    }
    
    func loadReminders() {
        reminders = repository.fetchAll()
        updateStats()
    }
    
    func updateStats() {
        stats.total = reminders.count
        stats.pending = reminders.filter { $0.statusEnum == .pending }.count
        stats.completed = reminders.filter { $0.statusEnum == .completed }.count
        stats.overdue = reminders.filter { $0.isOverdue }.count
    }
    
    func completeReminder(_ reminder: Reminder) {
        reminder.complete()
        repository.update(reminder)
        loadReminders()
    }
    
    func snoozeReminder(_ reminder: Reminder, minutes: Int) {
        reminder.snooze(minutes: minutes)
        repository.update(reminder)
        loadReminders()
    }
    
    func deleteReminder(_ reminder: Reminder) {
        repository.delete(reminder)
        loadReminders()
    }
    
    private func startNaggingTimer() {
        naggingTimer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { _ in
            self.checkNaggingReminders()
        }
    }
    
    private func checkNaggingReminders() {
        let overdueReminders = reminders.filter { $0.isOverdue && $0.naggingEnabled }
        
        for reminder in overdueReminders {
            // Check if we should show nagging based on intensity
            let lastNagKey = "lastNag_\(reminder.id.uuidString)"
            let lastNagTime = UserDefaults.standard.object(forKey: lastNagKey) as? Date ?? Date.distantPast
            let interval = reminder.naggingIntensityEnum.interval
            
            if Date().timeIntervalSince(lastNagTime) >= interval {
                // Trigger local notification
                reminder.scheduleNotification()
                UserDefaults.standard.set(Date(), forKey: lastNagKey)
            }
        }
    }
}

// MARK: - Quick Stats View
struct QuickStatsView: View {
    let stats: ReminderStats
    
    var body: some View {
        HStack(spacing: 12) {
            StatCard(
                title: "Total",
                value: "\(stats.total)",
                icon: "chart.bar.fill",
                color: .blue
            )
            
            StatCard(
                title: "Pending",
                value: "\(stats.pending)",
                icon: "clock.fill",
                color: .orange
            )
            
            StatCard(
                title: "Done",
                value: "\(stats.completed)",
                icon: "checkmark.circle.fill",
                color: .green
            )
            
            StatCard(
                title: "Overdue",
                value: "\(stats.overdue)",
                icon: "exclamationmark.triangle.fill",
                color: .red
            )
        }
    }
}

struct StatCard: View {
    let title: String
    let value: String
    let icon: String
    let color: Color
    
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: icon)
                    .font(.caption)
                    .foregroundColor(color)
                Spacer()
            }
            Text(value)
                .font(.title2)
                .fontWeight(.bold)
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(color.opacity(0.1))
        .cornerRadius(12)
    }
}

// MARK: - Filter Tabs
struct FilterTabsView: View {
    @Binding var selectedFilter: FilterType
    let stats: ReminderStats
    
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                FilterTab(
                    title: "All",
                    count: stats.total,
                    isSelected: selectedFilter == .all,
                    action: { selectedFilter = .all }
                )
                
                FilterTab(
                    title: "Pending",
                    count: stats.pending,
                    isSelected: selectedFilter == .pending,
                    action: { selectedFilter = .pending }
                )
                
                FilterTab(
                    title: "Completed",
                    count: stats.completed,
                    isSelected: selectedFilter == .completed,
                    action: { selectedFilter = .completed }
                )
                
                FilterTab(
                    title: "Overdue",
                    count: stats.overdue,
                    isSelected: selectedFilter == .overdue,
                    isOverdue: true,
                    action: { selectedFilter = .overdue }
                )
            }
        }
    }
}

struct FilterTab: View {
    let title: String
    let count: Int
    let isSelected: Bool
    var isOverdue: Bool = false
    let action: () -> Void
    
    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title)
                if count > 0 {
                    Text("\(count)")
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(isOverdue ? Color.red : Color.secondary.opacity(0.2))
                        .foregroundColor(isOverdue ? .white : .primary)
                        .cornerRadius(8)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(isSelected ? Color.orange.opacity(0.2) : Color.gray.opacity(0.1))
            .foregroundColor(isSelected ? .orange : .primary)
            .cornerRadius(20)
        }
    }
}

// MARK: - Reminder Card View
struct ReminderCardView: View {
    let reminder: Reminder
    let onComplete: () -> Void
    let onSnooze: (Int) -> Void
    let onDelete: () -> Void
    
    @State private var showingActions = false
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Header
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(reminder.title)
                        .font(.headline)
                        .strikethrough(reminder.statusEnum == .completed)
                    
                    if let description = reminder.reminderDescription {
                        Text(description)
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .lineLimit(2)
                    }
                }
                
                Spacer()
                
                if reminder.statusEnum == .pending {
                    Menu {
                        Button(action: onComplete) {
                            Label("Complete", systemImage: "checkmark.circle")
                        }
                        
                        Menu("Snooze") {
                            Button("10 minutes") { onSnooze(10) }
                            Button("30 minutes") { onSnooze(30) }
                            Button("1 hour") { onSnooze(60) }
                            Button("Tomorrow") { onSnooze(1440) }
                        }
                        
                        Divider()
                        
                        Button(role: .destructive, action: onDelete) {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .foregroundColor(.secondary)
                    }
                } else {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(.green)
                }
            }
            
            // Tags
            HStack(spacing: 8) {
                // Priority
                Badge(
                    text: "\(reminder.priorityEnum.icon) \(reminder.priorityEnum.rawValue)",
                    color: reminder.priorityEnum.color
                )
                
                // Category
                Badge(
                    text: "\(reminder.categoryEnum.icon) \(reminder.categoryEnum.rawValue)",
                    color: .purple
                )
                
                // Nagging intensity if enabled
                if reminder.naggingEnabled && reminder.naggingIntensityEnum != .normal {
                    Badge(
                        text: reminder.naggingIntensityEnum.rawValue,
                        color: .orange
                    )
                }
                
                // Overdue indicator
                if reminder.isOverdue {
                    Badge(text: "Overdue", color: .red)
                }
            }
            
            // Due date
            HStack {
                Image(systemName: "calendar")
                    .font(.caption)
                    .foregroundColor(reminder.isOverdue ? .red : .secondary)
                
                Text(formatDueDate(reminder.dueDate))
                    .font(.caption)
                    .foregroundColor(reminder.isOverdue ? .red : .secondary)
                
                Spacer()
                
                if reminder.snoozeCount > 0 {
                    Text("Snoozed \(reminder.snoozeCount)x")
                        .font(.caption2)
                        .foregroundColor(.orange)
                }
            }
        }
        .padding()
        .background(Color(.systemBackground))
        .cornerRadius(12)
        .shadow(color: Color.black.opacity(0.05), radius: 5, x: 0, y: 2)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(borderColor, lineWidth: reminder.isOverdue && reminder.naggingEnabled ? 2 : 0)
        )
    }
    
    private var borderColor: Color {
        if reminder.isOverdue && reminder.naggingEnabled {
            switch reminder.naggingIntensityEnum {
            case .relentless: return .red
            case .aggressive: return .orange
            default: return .yellow
            }
        }
        return .clear
    }
    
    private func formatDueDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .abbreviated
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}

// MARK: - Badge Component
struct Badge: View {
    let text: String
    let color: Color
    
    var body: some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(color.opacity(0.2))
            .foregroundColor(color)
            .cornerRadius(8)
    }
}

// MARK: - Supporting Types
enum FilterType {
    case all, pending, completed, overdue
}

struct ReminderStats {
    var total = 0
    var pending = 0
    var completed = 0
    var overdue = 0
}

// MARK: - Nagging Alert View
struct NaggingAlertView: View {
    let reminder: Reminder
    @Environment(\.dismiss) private var dismiss
    @State private var isMuted = false
    
    var body: some View {
        VStack(spacing: 20) {
            // Alert icon with animation
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 60))
                .foregroundColor(.red)
                .scaleEffect(isMuted ? 1.0 : 1.2)
                .animation(.easeInOut(duration: 0.5).repeatForever(autoreverses: true), value: isMuted)
            
            Text("⚠️ Reminder Overdue!")
                .font(.title2)
                .fontWeight(.bold)
            
            Text(reminder.title)
                .font(.title3)
                .multilineTextAlignment(.center)
            
            if let description = reminder.reminderDescription {
                Text(description)
                    .font(.body)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            
            Text("Due \(formatRelativeDate(reminder.dueDate))")
                .font(.caption)
                .foregroundColor(.red)
            
            // Action buttons
            VStack(spacing: 12) {
                Button(action: {
                    reminder.complete()
                    dismiss()
                }) {
                    Label("Mark Complete", systemImage: "checkmark.circle.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .tint(.green)
                
                Menu {
                    Button("5 minutes") { snoozeAndDismiss(5) }
                    Button("15 minutes") { snoozeAndDismiss(15) }
                    Button("1 hour") { snoozeAndDismiss(60) }
                    Button("1 day") { snoozeAndDismiss(1440) }
                } label: {
                    Label("Snooze", systemImage: "clock.arrow.circlepath")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                
                Button(action: dismiss.callAsFunction) {
                    Text("Dismiss")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderless)
                .controlSize(.large)
                .foregroundColor(.secondary)
            }
            
            Text("This reminder will keep appearing until completed")
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding()
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
        .interactiveDismissDisabled()
    }
    
    private func snoozeAndDismiss(_ minutes: Int) {
        reminder.snooze(minutes: minutes)
        dismiss()
    }
    
    private func formatRelativeDate(_ date: Date) -> String {
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .full
        return formatter.localizedString(for: date, relativeTo: Date())
    }
}
