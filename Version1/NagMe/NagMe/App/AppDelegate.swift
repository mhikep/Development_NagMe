//
//  NagMe
//
//  Created by Michael Perez on 8/23/25.
//
// AppDelegate.swift
import UIKit
import UserNotifications
import CoreData

class AppDelegate: NSObject, UIApplicationDelegate {
    
    // MARK: - App Lifecycle
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        
        // Configure notification center
        configureNotifications()
        
        // Register for remote notifications if needed (for future push notifications)
        // application.registerForRemoteNotifications()
        
        // Handle app launched from notification
        if let notificationInfo = launchOptions?[.remoteNotification] as? [String: AnyObject] {
            handleNotificationLaunch(notificationInfo)
        }
        
        // Set app badge number to 0 on launch
        UIApplication.shared.applicationIconBadgeNumber = 0
        
        // Configure app appearance
        configureAppearance()
        
        return true
    }
    
    func applicationDidBecomeActive(_ application: UIApplication) {
        // Clear badge when app becomes active
        UIApplication.shared.applicationIconBadgeNumber = 0
        
        // Refresh notifications
        LocalNotificationManager.shared.refreshAllNotifications()
    }
    
    func applicationDidEnterBackground(_ application: UIApplication) {
        // Save any pending changes
        PersistenceController.shared.save()
        
        // Schedule background refresh
        LocalNotificationManager.shared.scheduleBackgroundRefresh()
    }
    
    func applicationWillTerminate(_ application: UIApplication) {
        // Save any pending changes
        PersistenceController.shared.save()
    }
    
    // MARK: - Notification Configuration
    
    private func configureNotifications() {
        UNUserNotificationCenter.current().delegate = self
        
        // Define notification actions
        let completeAction = UNNotificationAction(
            identifier: "COMPLETE_ACTION",
            title: "Complete",
            options: [.destructive]
        )
        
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
        
        // Create notification categories
        let reminderCategory = UNNotificationCategory(
            identifier: "REMINDER",
            actions: [completeAction, snooze10Action, snooze60Action, snoozeTomorrowAction],
            intentIdentifiers: [],
            options: [.customDismissAction]
        )
        
        let naggingCategory = UNNotificationCategory(
            identifier: "NAGGING_REMINDER",
            actions: [completeAction, snooze10Action, snooze60Action],
            intentIdentifiers: [],
            options: [.customDismissAction, .hiddenPreviewsShowTitle]
        )
        
        // Register categories
        UNUserNotificationCenter.current().setNotificationCategories([
            reminderCategory,
            naggingCategory
        ])
    }
    
    // MARK: - Appearance Configuration
    
    private func configureAppearance() {
        // Configure navigation bar appearance
        let appearance = UINavigationBarAppearance()
        appearance.configureWithOpaqueBackground()
        appearance.backgroundColor = UIColor.systemBackground
        appearance.titleTextAttributes = [.foregroundColor: UIColor.label]
        appearance.largeTitleTextAttributes = [.foregroundColor: UIColor.label]
        
        UINavigationBar.appearance().standardAppearance = appearance
        UINavigationBar.appearance().compactAppearance = appearance
        UINavigationBar.appearance().scrollEdgeAppearance = appearance
        
        // Configure tab bar appearance
        let tabBarAppearance = UITabBarAppearance()
        tabBarAppearance.configureWithOpaqueBackground()
        tabBarAppearance.backgroundColor = UIColor.systemBackground
        
        UITabBar.appearance().standardAppearance = tabBarAppearance
        UITabBar.appearance().scrollEdgeAppearance = tabBarAppearance
    }
    
    // MARK: - Notification Handling
    
    private func handleNotificationLaunch(_ notificationInfo: [String: AnyObject]) {
        // Handle app launched from notification
        if let reminderId = notificationInfo["reminder_id"] as? String {
            // Navigate to specific reminder
            NotificationCenter.default.post(
                name: Notification.Name("OpenReminder"),
                object: nil,
                userInfo: ["reminder_id": reminderId]
            )
        }
    }
    
    // MARK: - Background Tasks
    
    func application(_ application: UIApplication, performFetchWithCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void) {
        // Perform background fetch
        LocalNotificationManager.shared.refreshOverdueReminders { hasNewData in
            completionHandler(hasNewData ? .newData : .noData)
        }
    }
}

// MARK: - UNUserNotificationCenterDelegate

extension AppDelegate: UNUserNotificationCenterDelegate {
    
    // Handle notification while app is in foreground
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification, withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        
        // Check if it's a nagging notification
        let isNagging = notification.request.content.categoryIdentifier == "NAGGING_REMINDER"
        
        if isNagging {
            // Always show nagging notifications
            completionHandler([.banner, .badge, .sound])
        } else {
            // Show other notifications as banners
            completionHandler([.banner, .badge])
        }
    }
    
    // Handle notification response (user tapped on notification or action)
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler completionHandler: @escaping () -> Void) {
        
        let userInfo = response.notification.request.content.userInfo
        guard let reminderId = userInfo["reminder_id"] as? String else {
            completionHandler()
            return
        }
        
        switch response.actionIdentifier {
        case "COMPLETE_ACTION":
            handleCompleteAction(reminderId: reminderId)
            
        case "SNOOZE_10":
            handleSnoozeAction(reminderId: reminderId, minutes: 10)
            
        case "SNOOZE_60":
            handleSnoozeAction(reminderId: reminderId, minutes: 60)
            
        case "SNOOZE_TOMORROW":
            handleSnoozeTomorrow(reminderId: reminderId)
            
        case UNNotificationDefaultActionIdentifier:
            // User tapped on notification
            openReminder(reminderId: reminderId)
            
        case UNNotificationDismissActionIdentifier:
            // User dismissed notification
            handleDismissAction(reminderId: reminderId)
            
        default:
            break
        }
        
        completionHandler()
    }
    
    // MARK: - Action Handlers
    
    private func handleCompleteAction(reminderId: String) {
        Task {
            await ReminderRepository.shared.completeReminder(withId: reminderId)
            
            // Remove all pending notifications for this reminder
            LocalNotificationManager.shared.cancelNotifications(for: reminderId)
            
            // Update badge count
            updateBadgeCount()
            
            // Post notification to update UI
            NotificationCenter.default.post(
                name: Notification.Name("ReminderCompleted"),
                object: nil,
                userInfo: ["reminder_id": reminderId]
            )
        }
    }
    
    private func handleSnoozeAction(reminderId: String, minutes: Int) {
        Task {
            await ReminderRepository.shared.snoozeReminder(
                withId: reminderId,
                minutes: minutes
            )
            
            // Cancel existing notifications
            LocalNotificationManager.shared.cancelNotifications(for: reminderId)
            
            // Schedule new notification
            if let reminder = await ReminderRepository.shared.getReminder(withId: reminderId) {
                LocalNotificationManager.shared.scheduleNotification(for: reminder)
            }
            
            // Update UI
            NotificationCenter.default.post(
                name: Notification.Name("ReminderSnoozed"),
                object: nil,
                userInfo: ["reminder_id": reminderId, "minutes": minutes]
            )
        }
    }
    
    private func handleSnoozeTomorrow(reminderId: String) {
        Task {
            await ReminderRepository.shared.snoozeTomorrow(withId: reminderId)
            
            // Cancel existing notifications
            LocalNotificationManager.shared.cancelNotifications(for: reminderId)
            
            // Schedule new notification
            if let reminder = await ReminderRepository.shared.getReminder(withId: reminderId) {
                LocalNotificationManager.shared.scheduleNotification(for: reminder)
            }
            
            // Update UI
            NotificationCenter.default.post(
                name: Notification.Name("ReminderSnoozed"),
                object: nil,
                userInfo: ["reminder_id": reminderId, "until": "tomorrow"]
            )
        }
    }
    
    private func handleDismissAction(reminderId: String) {
        // Log dismissal for analytics
        print("User dismissed notification for reminder: \(reminderId)")
        
        // If it's a nagging reminder, schedule the next nag
        Task {
            if let reminder = await ReminderRepository.shared.getReminder(withId: reminderId),
               reminder.naggingEnabled {
                LocalNotificationManager.shared.scheduleNextNag(for: reminder)
            }
        }
    }
    
    private func openReminder(reminderId: String) {
        // Post notification to open specific reminder
        NotificationCenter.default.post(
            name: Notification.Name("OpenReminder"),
            object: nil,
            userInfo: ["reminder_id": reminderId]
        )
    }
    
    private func updateBadgeCount() {
        Task {
            let overdueCount = await ReminderRepository.shared.getOverdueCount()
            
            await MainActor.run {
                UIApplication.shared.applicationIconBadgeNumber = overdueCount
            }
        }
    }
}

// MARK: - Notification Names Extension

extension Notification.Name {
    static let reminderCompleted = Notification.Name("ReminderCompleted")
    static let reminderSnoozed = Notification.Name("ReminderSnoozed")
    static let openReminder = Notification.Name("OpenReminder")
}
