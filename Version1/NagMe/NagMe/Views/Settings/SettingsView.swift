
//  NagMe
//
//  Created by Michael Perez on 8/23/25.
//
// SettingsView.swift
import SwiftUI
import CoreData

struct SettingsView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @EnvironmentObject var notificationManager: LocalNotificationManager
    
    var body: some View {
        NavigationView {
            Form {
                // Your existing settings sections here...
                
                // ADD THIS TESTING SECTION:
                Section {
                    Button(action: testImmediateNotification) {
                        Label("Test Immediate Notification", systemImage: "bell.badge")
                    }
                    
                    Button(action: testDelayedNotification) {
                        Label("Test in 10 Seconds", systemImage: "clock")
                    }
                    
                    Button(action: testNaggingNotifications) {
                        Label("Test Nagging (Aggressive)", systemImage: "bell.badge.fill")
                            .foregroundColor(.orange)
                    }
                } header: {
                    Text("Test Notifications")
                } footer: {
                    Text("Use these to test different notification types")
                }
            }
            .navigationTitle("Settings")
        }
    }
    
    // ADD THESE TEST FUNCTIONS HERE:
    func testImmediateNotification() {
        let reminder = createTestReminder(
            title: "Test: Immediate Notification",
            secondsFromNow: 1,
            priority: .high,
            naggingEnabled: false
        )
        notificationManager.scheduleNotification(for: reminder)
    }
    
    func testDelayedNotification() {
        let reminder = createTestReminder(
            title: "Test: Delayed Notification",
            secondsFromNow: 10,
            priority: .medium,
            naggingEnabled: false
        )
        notificationManager.scheduleNotification(for: reminder)
    }
    
    func testNaggingNotifications() {
        let reminder = createTestReminder(
            title: "Test: Nagging Reminder",
            secondsFromNow: 5,
            priority: .high,
            naggingEnabled: true,
            naggingIntensity: .aggressive
        )
        notificationManager.scheduleNotification(for: reminder)
        _ = notificationManager.scheduleNaggingNotifications(for: reminder, maxCount: 5)
    }
    
    // ADD THIS HELPER FUNCTION:
    func createTestReminder(
        title: String,
        secondsFromNow: TimeInterval,
        priority: Reminder.Priority,
        naggingEnabled: Bool,
        naggingIntensity: Reminder.NaggingIntensity = .normal
    ) -> Reminder {
        let reminder = Reminder(context: viewContext)
        reminder.id = UUID()
        reminder.title = title
        reminder.reminderDescription = "This is a test notification"
        reminder.dueDate = Date().addingTimeInterval(secondsFromNow)
        reminder.priorityEnum = priority
        reminder.categoryEnum = .personal
        reminder.statusEnum = .pending
        reminder.naggingEnabled = naggingEnabled
        reminder.naggingIntensityEnum = naggingIntensity
        reminder.createdDate = Date()
        
        // Note: We're NOT saving to Core Data - this is just for testing
        return reminder
    }
}
