//
// LocationManager.swift
//  NagMe
//
//  Created by Michael Perez on 8/23/25.
//
// LocationManager.swift
// LocationManager.swift
import Foundation
import CoreLocation
import UserNotifications

class LocationManager: NSObject, ObservableObject {
    static let shared = LocationManager()
    
    private let locationManager = CLLocationManager()
    @Published var currentLocation: CLLocation?
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    
    // Store location-based reminders
    private var locationReminders: [LocationReminder] = []
    
    struct LocationReminder {
        let reminderId: UUID
        let location: CLLocation
        let radius: CLLocationDistance
        let notifyOnEntry: Bool
        let notifyOnExit: Bool
    }
    
    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = locationManager.authorizationStatus
    }
    
    // MARK: - Public Methods
    
    func requestAuthorization() {
        locationManager.requestWhenInUseAuthorization()
    }
    
    func startMonitoring() {
        if authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways {
            locationManager.startUpdatingLocation()
        }
    }
    
    func stopMonitoring() {
        locationManager.stopUpdatingLocation()
    }
    
    func addLocationReminder(
        for reminder: Reminder,
        location: CLLocation,
        radius: CLLocationDistance = 100,
        notifyOnEntry: Bool = true,
        notifyOnExit: Bool = false
    ) {
        guard authorizationStatus == .authorizedWhenInUse || authorizationStatus == .authorizedAlways else {
            print("Location services not authorized")
            return
        }
        
        // Create geofence region
        let identifier = reminder.id?.uuidString ?? UUID().uuidString
        let region = CLCircularRegion(
            center: location.coordinate,
            radius: radius,
            identifier: identifier
        )
        
        region.notifyOnEntry = notifyOnEntry
        region.notifyOnExit = notifyOnExit
        
        // Start monitoring
        locationManager.startMonitoring(for: region)
        
        // Store reminder info
        let locationReminder = LocationReminder(
            reminderId: reminder.id ?? UUID(),
            location: location,
            radius: radius,
            notifyOnEntry: notifyOnEntry,
            notifyOnExit: notifyOnExit
        )
        locationReminders.append(locationReminder)
    }
    
    func removeLocationReminder(for reminderId: UUID) {
        // Stop monitoring region
        let identifier = reminderId.uuidString
        for region in locationManager.monitoredRegions {
            if region.identifier == identifier {
                locationManager.stopMonitoring(for: region)
                break
            }
        }
        
        // Remove from stored reminders
        locationReminders.removeAll { $0.reminderId == reminderId }
    }
    
    func removeAllLocationReminders() {
        // Stop monitoring all regions
        for region in locationManager.monitoredRegions {
            locationManager.stopMonitoring(for: region)
        }
        
        // Clear stored reminders
        locationReminders.removeAll()
    }
    
    // MARK: - Location to Address
    
    func reverseGeocode(location: CLLocation, completion: @escaping (String?) -> Void) {
        let geocoder = CLGeocoder()
        
        geocoder.reverseGeocodeLocation(location) { placemarks, error in
            guard error == nil,
                  let placemark = placemarks?.first else {
                completion(nil)
                return
            }
            
            // Build address string
            var addressComponents: [String] = []
            
            if let name = placemark.name {
                addressComponents.append(name)
            }
            if let street = placemark.thoroughfare {
                addressComponents.append(street)
            }
            if let city = placemark.locality {
                addressComponents.append(city)
            }
            if let state = placemark.administrativeArea {
                addressComponents.append(state)
            }
            
            let address = addressComponents.joined(separator: ", ")
            completion(address.isEmpty ? nil : address)
        }
    }
    
    // MARK: - Search for Location
    
    func searchLocation(query: String, completion: @escaping ([CLPlacemark]) -> Void) {
        let geocoder = CLGeocoder()
        
        geocoder.geocodeAddressString(query) { placemarks, error in
            guard error == nil,
                  let placemarks = placemarks else {
                completion([])
                return
            }
            
            completion(placemarks)
        }
    }
}

// MARK: - CLLocationManagerDelegate

extension LocationManager: CLLocationManagerDelegate {
    
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        authorizationStatus = manager.authorizationStatus
        
        switch authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            startMonitoring()
        case .denied, .restricted:
            stopMonitoring()
        case .notDetermined:
            break
        @unknown default:
            break
        }
    }
    
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last else { return }
        currentLocation = location
    }
    
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("Location manager failed with error: \(error.localizedDescription)")
    }
    
    // MARK: - Geofencing
    
    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) {
        guard let circularRegion = region as? CLCircularRegion else { return }
        
        handleGeofenceEvent(
            for: circularRegion.identifier,
            eventType: .entry
        )
    }
    
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        guard let circularRegion = region as? CLCircularRegion else { return }
        
        handleGeofenceEvent(
            for: circularRegion.identifier,
            eventType: .exit
        )
    }
    
    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) {
        print("Monitoring failed for region: \(region?.identifier ?? "unknown"), error: \(error.localizedDescription)")
    }
    
    // MARK: - Private Methods
    
    private enum GeofenceEventType {
        case entry
        case exit
    }
    
    private func handleGeofenceEvent(for identifier: String, eventType: GeofenceEventType) {
        // Find associated reminder
        guard let reminderId = UUID(uuidString: identifier),
              let locationReminder = locationReminders.first(where: { $0.reminderId == reminderId }) else {
            return
        }
        
        // Trigger notification
        Task {
            if let reminder = await ReminderRepository.shared.getReminder(withId: reminderId.uuidString) {
                triggerLocationNotification(
                    for: reminder,
                    eventType: eventType
                )
            }
        }
    }
    
    private func triggerLocationNotification(for reminder: Reminder, eventType: GeofenceEventType) {
        let content = UNMutableNotificationContent()
        content.title = eventType == .entry ? "📍 Arrived at Location" : "📍 Left Location"
        content.body = reminder.title
        content.sound = .default
        content.categoryIdentifier = "REMINDER"
        content.userInfo = ["reminder_id": reminder.id?.uuidString ?? ""]
        
        // Immediate trigger
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        
        let request = UNNotificationRequest(
            identifier: "\(reminder.id?.uuidString ?? "")_location_\(Date().timeIntervalSince1970)",
            content: content,
            trigger: trigger
        )
        
        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Failed to schedule location notification: \(error)")
            }
        }
    }
}

// MARK: - SwiftUI Preview Helper

extension LocationManager {
    static var preview: LocationManager {
        let manager = LocationManager()
        manager.currentLocation = CLLocation(latitude: 37.7749, longitude: -122.4194) // San Francisco
        manager.authorizationStatus = .authorizedWhenInUse
        return manager
    }
}
