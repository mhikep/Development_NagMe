//
//  NagMe
//
//  Created by Michael Perez on 8/23/25.
//
// CreateReminderView.swift
import SwiftUI
import NaturalLanguage
import CoreLocation

struct CreateReminderView: View {
    @Environment(\.managedObjectContext) private var viewContext
    @Environment(\.dismiss) private var dismiss
    
    @StateObject private var viewModel = CreateReminderViewModel()
    @State private var currentStep: CreationStep = .smartInput
    @State private var isProcessing = false
    
    var body: some View {
        NavigationView {
            VStack {
                // Step indicator
                StepIndicator(currentStep: currentStep)
                    .padding()
                
                // Content based on step
                Group {
                    switch currentStep {
                    case .smartInput:
                        SmartInputView(
                            text: $viewModel.naturalLanguageInput,
                            isProcessing: $isProcessing,
                            onProcess: processNaturalLanguage,
                            onManualCreate: { currentStep = .form }
                        )
                    
                    case .form:
                        ReminderFormView(
                            viewModel: viewModel,
                            onNext: { currentStep = .preview },
                            onBack: { currentStep = .smartInput }
                        )
                    
                    case .preview:
                        PreviewCardView(
                            viewModel: viewModel,
                            onSave: saveReminder,
                            onBack: { currentStep = .form }
                        )
                    }
                }
                .animation(.easeInOut, value: currentStep)
                
                Spacer()
            }
            .navigationTitle("Create Reminder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
    
    private func processNaturalLanguage() {
        isProcessing = true
        
        Task {
            await viewModel.processNaturalLanguage()
            isProcessing = false
            if viewModel.title != "" {
                currentStep = .form
            }
        }
    }
    
    private func saveReminder() {
        viewModel.saveReminder(context: viewContext)
        dismiss()
    }
}

// MARK: - Creation Steps
enum CreationStep: Int, CaseIterable {
    case smartInput = 0
    case form = 1
    case preview = 2
    
    var title: String {
        switch self {
        case .smartInput: return "Smart Input"
        case .form: return "Details"
        case .preview: return "Preview"
        }
    }
}

// MARK: - Step Indicator
struct StepIndicator: View {
    let currentStep: CreationStep
    
    var body: some View {
        HStack(spacing: 20) {
            ForEach(CreationStep.allCases, id: \.self) { step in
                HStack {
                    Circle()
                        .fill(step.rawValue <= currentStep.rawValue ? Color.orange : Color.gray.opacity(0.3))
                        .frame(width: 30, height: 30)
                        .overlay(
                            Text("\(step.rawValue + 1)")
                                .font(.caption)
                                .foregroundColor(.white)
                        )
                    
                    if step != CreationStep.allCases.last {
                        Rectangle()
                            .fill(step.rawValue < currentStep.rawValue ? Color.orange : Color.gray.opacity(0.3))
                            .frame(height: 2)
                    }
                }
            }
        }
    }
}

// MARK: - Smart Input View
struct SmartInputView: View {
    @Binding var text: String
    @Binding var isProcessing: Bool
    let onProcess: () -> Void
    let onManualCreate: () -> Void
    
    let examples = [
        "Remind me to call mom tomorrow at 3pm - make it aggressive",
        "Buy groceries every Saturday morning - gentle reminders only",
        "Take medication daily at 8am - relentless nagging",
        "Submit weekly reports every Friday at 5pm",
        "Doctor checkup every 3 months - normal intensity",
        "Water plants every Tuesday and Thursday"
    ]
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Header card
                VStack(spacing: 16) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 50))
                        .foregroundColor(.orange)
                        .padding()
                        .background(
                            LinearGradient(
                                colors: [Color.orange.opacity(0.2), Color.yellow.opacity(0.2)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .clipShape(Circle())
                    
                    Text("Smart Reminder Creation")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    Text("Just tell me what you need to remember, and I'll handle the details")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                }
                .padding()
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(
                        colors: [Color.orange.opacity(0.1), Color.yellow.opacity(0.1)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .cornerRadius(16)
                
                // Input area
                VStack(alignment: .leading, spacing: 12) {
                    Text("What would you like to be reminded about?")
                        .font(.headline)
                    
                    TextEditor(text: $text)
                        .frame(minHeight: 100)
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                        .overlay(
                            RoundedRectangle(cornerRadius: 8)
                                .stroke(Color.orange.opacity(0.3), lineWidth: 1)
                        )
                    
                    // Action buttons
                    HStack(spacing: 12) {
                        Button(action: onProcess) {
                            HStack {
                                if isProcessing {
                                    ProgressView()
                                        .progressViewStyle(CircularProgressViewStyle())
                                        .scaleEffect(0.8)
                                } else {
                                    Image(systemName: "bolt.fill")
                                }
                                Text(isProcessing ? "Processing..." : "Create Smart Reminder")
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.large)
                        .tint(.orange)
                        .disabled(text.isEmpty || isProcessing)
                        
                        Button(action: onManualCreate) {
                            Image(systemName: "square.and.pencil")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }
                }
                .padding()
                
                // Examples
                VStack(alignment: .leading, spacing: 12) {
                    Label("Example Reminders", systemImage: "lightbulb.fill")
                        .font(.headline)
                        .foregroundColor(.orange)
                    
                    ForEach(examples, id: \.self) { example in
                        Button(action: { text = example }) {
                            Text(""\(example)"")
                                .font(.caption)
                                .foregroundColor(.primary)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(12)
                                .background(Color.orange.opacity(0.05))
                                .cornerRadius(8)
                        }
                    }
                }
                .padding()
                
                // What I understand
                VStack(alignment: .leading, spacing: 12) {
                    Label("What I Can Understand", systemImage: "brain.head.profile")
                        .font(.headline)
                        .foregroundColor(.blue)
                    
                    UnderstandingRow(
                        icon: "clock.fill",
                        text: "Times: \"at 3pm\", \"in 2 hours\", \"tomorrow morning\"",
                        color: .blue
                    )
                    
                    UnderstandingRow(
                        icon: "calendar",
                        text: "Dates: \"tomorrow\", \"next Friday\", \"in 3 days\"",
                        color: .green
                    )
                    
                    UnderstandingRow(
                        icon: "arrow.clockwise",
                        text: "Recurring: \"daily\", \"every week\", \"monthly\"",
                        color: .purple
                    )
                    
                    UnderstandingRow(
                        icon: "location.fill",
                        text: "Locations: \"at the store\", \"when I get home\"",
                        color: .red
                    )
                }
                .padding()
            }
            .padding()
        }
    }
}

struct UnderstandingRow: View {
    let icon: String
    let text: String
    let color: Color
    
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .foregroundColor(color)
                .frame(width: 20)
            Text(text)
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }
}

// MARK: - Reminder Form View
struct ReminderFormView: View {
    @ObservedObject var viewModel: CreateReminderViewModel
    let onNext: () -> Void
    let onBack: () -> Void
    
    @State private var showingDatePicker = false
    @State private var showingLocationPicker = false
    @State private var newTag = ""
    @State private var newSubtask = ""
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Basic Info
                VStack(alignment: .leading, spacing: 16) {
                    Text("Reminder Details")
                        .font(.headline)
                    
                    // Title
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Title", systemImage: "textformat")
                        TextField("What do you need to remember?", text: $viewModel.title)
                            .textFieldStyle(.roundedBorder)
                    }
                    
                    // Description
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Description", systemImage: "text.alignleft")
                        TextEditor(text: $viewModel.description)
                            .frame(minHeight: 80)
                            .padding(4)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.gray.opacity(0.3), lineWidth: 1)
                            )
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(12)
                
                // Date & Time
                VStack(alignment: .leading, spacing: 16) {
                    Label("Due Date & Time", systemImage: "calendar.badge.clock")
                        .font(.headline)
                    
                    DatePicker(
                        "Due Date",
                        selection: $viewModel.dueDate,
                        in: Date()...
                    )
                    .datePickerStyle(.graphical)
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(12)
                
                // Priority & Category
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Priority", systemImage: "flag.fill")
                        Picker("Priority", selection: $viewModel.priority) {
                            ForEach(Reminder.Priority.allCases, id: \.self) { priority in
                                HStack {
                                    Text(priority.icon)
                                    Text(priority.rawValue.capitalized)
                                }
                                .tag(priority)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                    }
                    
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Category", systemImage: "square.grid.2x2.fill")
                        Picker("Category", selection: $viewModel.category) {
                            ForEach(Reminder.Category.allCases, id: \.self) { category in
                                HStack {
                                    Text(category.icon)
                                    Text(category.rawValue.capitalized)
                                }
                                .tag(category)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: .infinity)
                        .padding(8)
                        .background(Color.gray.opacity(0.1))
                        .cornerRadius(8)
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(12)
                
                // Recurrence
                VStack(alignment: .leading, spacing: 16) {
                    Label("Recurrence Pattern", systemImage: "arrow.clockwise")
                        .font(.headline)
                    
                    Picker("Recurrence", selection: $viewModel.recurrence) {
                        ForEach(Reminder.RecurrenceType.allCases, id: \.self) { type in
                            Text(type.rawValue.capitalized).tag(type)
                        }
                    }
                    .pickerStyle(.segmented)
                    
                    if viewModel.recurrence == .custom {
                        CustomRecurrenceView(customRecurrence: $viewModel.customRecurrence)
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(12)
                
                // Nagging Settings
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label("Enable Nagging Reminders", systemImage: "bell.badge.fill")
                            .font(.headline)
                        Spacer()
                        Toggle("", isOn: $viewModel.naggingEnabled)
                    }
                    
                    Text("Keep showing alerts until you mark this as complete")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    
                    if viewModel.naggingEnabled {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Nagging Intensity", systemImage: "bolt.fill")
                            
                            Picker("Intensity", selection: $viewModel.naggingIntensity) {
                                ForEach(Reminder.NaggingIntensity.allCases, id: \.self) { intensity in
                                    VStack(alignment: .leading) {
                                        Text(intensity.rawValue.capitalized)
                                        Text(intensityDescription(intensity))
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                    }
                                    .tag(intensity)
                                }
                            }
                            .pickerStyle(.wheel)
                            .frame(height: 120)
                        }
                    }
                }
                .padding()
                .background(Color.orange.opacity(0.1))
                .cornerRadius(12)
                
                // Tags
                VStack(alignment: .leading, spacing: 12) {
                    Label("Tags", systemImage: "tag.fill")
                        .font(.headline)
                    
                    FlowLayout(spacing: 8) {
                        ForEach(viewModel.tags, id: \.self) { tag in
                            TagView(tag: tag) {
                                viewModel.tags.removeAll { $0 == tag }
                            }
                        }
                    }
                    
                    HStack {
                        TextField("Add tag", text: $newTag)
                            .textFieldStyle(.roundedBorder)
                            .onSubmit {
                                if !newTag.isEmpty {
                                    viewModel.tags.append(newTag)
                                    newTag = ""
                                }
                            }
                        
                        Button(action: {
                            if !newTag.isEmpty {
                                viewModel.tags.append(newTag)
                                newTag = ""
                            }
                        }) {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(.orange)
                        }
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(12)
                
                // Subtasks
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("Subtasks (\(viewModel.subtasks.count))", systemImage: "checklist")
                            .font(.headline)
                        Spacer()
                        Button(action: { viewModel.subtasks.append(Subtask(title: "", completed: false)) }) {
                            Image(systemName: "plus.circle.fill")
                                .foregroundColor(.orange)
                        }
                    }
                    
                    ForEach($viewModel.subtasks.indices, id: \.self) { index in
                        HStack {
                            TextField("Subtask \(index + 1)", text: $viewModel.subtasks[index].title)
                                .textFieldStyle(.roundedBorder)
                            
                            Button(action: {
                                viewModel.subtasks.remove(at: index)
                            }) {
                                Image(systemName: "trash")
                                    .foregroundColor(.red)
                            }
                        }
                    }
                }
                .padding()
                .background(Color.gray.opacity(0.05))
                .cornerRadius(12)
                
                // Action Buttons
                HStack(spacing: 12) {
                    Button(action: onBack) {
                        Label("Back", systemImage: "arrow.left")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    
                    Button(action: onNext) {
                        Label("Preview", systemImage: "arrow.right")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.orange)
                    .disabled(viewModel.title.isEmpty)
                }
                .padding(.vertical)
            }
            .padding()
        }
    }
    
    private func intensityDescription(_ intensity: Reminder.NaggingIntensity) -> String {
        switch intensity {
        case .gentle: return "Polite reminders every 30 minutes"
        case .normal: return "Standard alerts every 10 minutes"
        case .aggressive: return "Urgent alerts every 5 minutes"
        case .relentless: return "Maximum intensity every 2 minutes"
        }
    }
}

// MARK: - Preview Card View
struct PreviewCardView: View {
    @ObservedObject var viewModel: CreateReminderViewModel
    let onSave: () -> Void
    let onBack: () -> Void
    
    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                // Header
                VStack(spacing: 8) {
                    Text("Preview Your Reminder")
                        .font(.title2)
                        .fontWeight(.bold)
                    
                    Text("Review your reminder before saving")
                        .font(.subheadline)
                        .foregroundColor(.secondary)
                }
                .padding()
                
                // Preview Card
                VStack(alignment: .leading, spacing: 16) {
                    // Title and Description
                    VStack(alignment: .leading, spacing: 8) {
                        Text(viewModel.title)
                            .font(.title3)
                            .fontWeight(.bold)
                        
                        if !viewModel.description.isEmpty {
                            Text(viewModel.description)
                                .font(.body)
                                .foregroundColor(.secondary)
                        }
                    }
                    
                    // Badges
                    FlowLayout(spacing: 8) {
                        Badge(
                            text: "\(viewModel.priority.icon) \(viewModel.priority.rawValue) priority",
                            color: viewModel.priority.color
                        )
                        
                        Badge(
                            text: "\(viewModel.category.icon) \(viewModel.category.rawValue)",
                            color: .purple
                        )
                        
                        if viewModel.naggingEnabled && viewModel.naggingIntensity != .normal {
                            Badge(
                                text: viewModel.naggingIntensity.rawValue.capitalized,
                                color: .orange
                            )
                        }
                        
                        if viewModel.recurrence != .none {
                            Badge(
                                text: viewModel.recurrence.rawValue,
                                color: .blue
                            )
                        }
                    }
                    
                    Divider()
                    
                    // Date and Time
                    Label {
                        Text("Due: \(viewModel.dueDate.formatted(date: .complete, time: .shortened))")
                    } icon: {
                        Image(systemName: "calendar")
                            .foregroundColor(.orange)
                    }
                    
                    // Tags
                    if !viewModel.tags.isEmpty {
                        Label {
                            FlowLayout(spacing: 4) {
                                ForEach(viewModel.tags, id: \.self) { tag in
                                    Text(tag)
                                        .font(.caption)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(Color.gray.opacity(0.2))
                                        .cornerRadius(8)
                                }
                            }
                        } icon: {
                            Image(systemName: "tag")
                                .foregroundColor(.blue)
                        }
                    }
                    
                    // Subtasks
                    if !viewModel.subtasks.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Subtasks (\(viewModel.subtasks.count))", systemImage: "checklist")
                                .font(.headline)
                            
                            ForEach(viewModel.subtasks, id: \.title) { subtask in
                                HStack {
                                    Image(systemName: "circle")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                    Text(subtask.title)
                                        .font(.body)
                                }
                            }
                        }
                    }
                }
                .padding()
                .background(
                    LinearGradient(
                        colors: [Color.white, Color.orange.opacity(0.05)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .cornerRadius(16)
                .shadow(color: Color.black.opacity(0.1), radius: 10, x: 0, y: 5)
                
                // Action Buttons
                HStack(spacing: 12) {
                    Button(action: onBack) {
                        Label("Edit Details", systemImage: "arrow.left")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    
                    Button(action: onSave) {
                        Label("Save Reminder", systemImage: "checkmark.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .tint(.green)
                }
                .padding(.vertical)
            }
            .padding()
        }
    }
}

// MARK: - View Model
class CreateReminderViewModel: ObservableObject {
    @Published var naturalLanguageInput = ""
    @Published var title = ""
    @Published var description = ""
    @Published var dueDate = Date().addingTimeInterval(3600) // 1 hour from now
    @Published var priority: Reminder.Priority = .medium
    @Published var category: Reminder.Category = .personal
    @Published var recurrence: Reminder.RecurrenceType = .none
    @Published var customRecurrence: CustomRecurrence? = nil
    @Published var naggingEnabled = true
    @Published var naggingIntensity: Reminder.NaggingIntensity = .normal
    @Published var location: String? = nil
    @Published var tags: [String] = []
    @Published var subtasks: [Subtask] = []
    @Published var delegatedToEmail: String? = nil
    
    func processNaturalLanguage() async {
        // Natural Language Processing
        // In a real app, this would call an AI API like OpenAI
        // For now, we'll use basic pattern matching
        
        let text = naturalLanguageInput.lowercased()
        
        // Extract title (remove time/date phrases)
        var extractedTitle = naturalLanguageInput
        let timePatterns = ["tomorrow", "today", "at \\d+", "daily", "weekly", "monthly"]
        for pattern in timePatterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) {
                extractedTitle = regex.stringByReplacingMatches(
                    in: extractedTitle,
                    options: [],
                    range: NSRange(location: 0, length: extractedTitle.count),
                    withTemplate: ""
                ).trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        title = extractedTitle
        
        // Extract date/time
        if text.contains("tomorrow") {
            dueDate = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        } else if text.contains("next week") {
            dueDate = Calendar.current.date(byAdding: .weekOfYear, value: 1, to: Date()) ?? Date()
        }
        
        // Extract time
        if let timeMatch = text.range(of: #"(\d{1,2})\s*(am|pm)"#, options: .regularExpression) {
            let timeStr = String(text[timeMatch])
            // Parse time and set it
            // ... time parsing logic
        }
        
        // Extract priority
        if text.contains("urgent") || text.contains("critical") {
            priority = .critical
        } else if text.contains("high") || text.contains("important") {
            priority = .high
        } else if text.contains("low") {
            priority = .low
        }
        
        // Extract intensity
        if text.contains("gentle") {
            naggingIntensity = .gentle
        } else if text.contains("aggressive") {
            naggingIntensity = .aggressive
        } else if text.contains("relentless") {
            naggingIntensity = .relentless
        }
        
        // Extract recurrence
        if text.contains("daily") || text.contains("every day") {
            recurrence = .daily
        } else if text.contains("weekly") || text.contains("every week") {
            recurrence = .weekly
        } else if text.contains("monthly") || text.contains("every month") {
            recurrence = .monthly
        } else if let match = text.range(of: #"every (\d+) (day|week|month)"#, options: .regularExpression) {
            recurrence = .custom
            // Parse custom recurrence
        }
        
        // Extract category
        if text.contains("work") || text.contains("meeting") || text.contains("report") {
            category = .work
        } else if text.contains("doctor") || text.contains("medication") || text.contains("health") {
            category = .health
        } else if text.contains("buy") || text.contains("groceries") || text.contains("shopping") {
            category = .shopping
        } else if text.contains("family") || text.contains("mom") || text.contains("dad") {
            category = .family
        }
    }
    
    func saveReminder(context: NSManagedObjectContext) {
        let reminder = Reminder(context: context)
        reminder.id = UUID()
        reminder.title = title
        reminder.reminderDescription = description.isEmpty ? nil : description
        reminder.dueDate = dueDate
        reminder.priorityEnum = priority
        reminder.categoryEnum = category
        reminder.statusEnum = .pending
        reminder.naggingEnabled = naggingEnabled
        reminder.naggingIntensityEnum = naggingIntensity
        reminder.recurrenceEnum = recurrence
        reminder.tags = tags.isEmpty ? nil : tags
        reminder.snoozeCount = 0
        reminder.createdDate = Date()
        reminder.updatedDate = Date()
        reminder.createdBy = UserDefaults.standard.string(forKey: "userEmail") ?? "unknown"
        reminder.delegatedToEmail = delegatedToEmail
        
        // Handle custom recurrence
        if recurrence == .custom, let custom = customRecurrence {
            reminder.recurrenceCustom = try? JSONEncoder().encode(custom)
        }
        
        // Handle subtasks
        if !subtasks.isEmpty {
            reminder.subtasks = try? JSONEncoder().encode(subtasks)
        }
        
        do {
            try context.save()
            reminder.scheduleNotification()
        } catch {
            print("Error saving reminder: \(error)")
        }
    }
}

// MARK: - Supporting Views
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = FlowResult(
            in: proposal.replacingUnspecifiedDimensions().width,
            subviews: subviews,
            spacing: spacing
        )
        return result.size
    }
    
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = FlowResult(
            in: bounds.width,
            subviews: subviews,
            spacing: spacing
        )
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: result.frames[index].minX + bounds.minX,
                                     y: result.frames[index].minY + bounds.minY),
                         proposal: ProposedViewSize(result.frames[index].size))
        }
    }
    
    struct FlowResult {
        var size: CGSize = .zero
        var frames: [CGRect] = []
        
        init(in maxWidth: CGFloat, subviews: Subviews, spacing: CGFloat) {
            var currentX: CGFloat = 0
            var currentY: CGFloat = 0
            var lineHeight: CGFloat = 0
            
            for subview in subviews {
                let size = subview.sizeThatFits(.unspecified)
                
                if currentX + size.width > maxWidth && currentX > 0 {
                    currentX = 0
                    currentY += lineHeight + spacing
                    lineHeight = 0
                }
                
                frames.append(CGRect(origin: CGPoint(x: currentX, y: currentY), size: size))
                lineHeight = max(lineHeight, size.height)
                currentX += size.width + spacing
            }
            
            self.size = CGSize(width: maxWidth, height: currentY + lineHeight)
        }
    }
}

struct TagView: View {
    let tag: String
    let onDelete: () -> Void
    
    var body: some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(.caption)
            Button(action: onDelete) {
                Image(systemName: "xmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Color.orange.opacity(0.2))
        .cornerRadius(20)
    }
}

struct CustomRecurrenceView: View {
    @Binding var customRecurrence: CustomRecurrence?
    
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Custom Recurrence Settings")
                .font(.headline)
            
            // Implementation of custom recurrence UI
            // ... (interval, type, days of week, end date)
        }
    }
}
