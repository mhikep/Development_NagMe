//
//  ContentView.swift
//  NagMe
//
//  Created by Michael Perez on 8/22/25.
//

import SwiftUI

struct ContentView: View {
    @EnvironmentObject var notificationManager: LocalNotificationManager
    @State private var selectedTab = 0
    
    var body: some View {
        TabView(selection: $selectedTab) {
            DashboardView()
                .tabItem {
                    Label("Dashboard", systemImage: "house.fill")
                }
                .tag(0)
                .badge(notificationManager.overdueCount)
            
            // ... other tabs
        }
        .onAppear {
            // Request permission on first launch
            notificationManager.requestAuthorization()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            // Refresh when day changes
            notificationManager.refreshAllNotifications()
        }
    }
}
