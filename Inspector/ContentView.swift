import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import AppKit
import Algorithms

// MARK: - Data Models

struct Galaxy: Identifiable, Codable, Hashable {
    let id = UUID()
    let objectID: String
    let ra: Double
    let dec: Double
    let redshift: Double?
    let Muv: Double?
    let tile: String?
    let chi2: Double?
    let Sz: Int?
    let Pzgtr7: Double?
    let delta_chi2: Double?
    let beta: Double?
    let pdfPath: String?
    
    // Custom coding keys to match CSV headers
    private enum CodingKeys: String, CodingKey {
        case objectID = "id"
        case ra = "ra"
        case dec = "dec"
        case redshift = "zbest"
        case Muv = "Muv"
        case tile = "tile"
        case chi2 = "chi2"
        case Sz = "Sz"
        case Pzgtr7 = "Pzgtr7"
        case delta_chi2 = "delta_chi2"
        case beta = "beta"
        case pdfPath = "pdf_path"
    }
    
    // MARK: - Formatted Properties for Display
    
    var raFormatted: String {
        String(format: "%.5f", ra)
    }
    
    var decFormatted: String {
        String(format: "%.5f", dec)
    }
    
    var tileFormatted: String {
        tile ?? "—"
    }
    
    
    var redshiftFormatted: String {
        if let z = redshift {
            return String(format: "%.3f", z)
        } else {
            return "—"
        }
    }
    
    var muvFormatted: String {
        if let muv = Muv {
            return String(format: "%.2f", muv)
        } else {
            return "—"
        }
    }
    
    var chi2Formatted: String {
        if let chi2 = chi2 {
            return String(format: "%.2f", chi2)
        } else {
            return "—"
        }
    }
    
    var szFormatted: String {
        if let sz = Sz {
            return String(sz)
        } else {
            return "—"
        }
    }
    
    var pzgtr7Formatted: String {
        if let pzgtr7 = Pzgtr7 {
            return String(format: "%.0f%%", pzgtr7 * 100)
        } else {
            return "—"
        }
    }
    
    var deltaChi2Formatted: String {
        if let deltaChi2 = delta_chi2 {
            return String(format: "%.2f", deltaChi2)
        } else {
            return "—"
        }
    }
    
    var betaFormatted: String {
        if let beta = beta {
            return String(format: "%.2f", beta)
        } else {
            return "—"
        }
    }
}

struct Annotation: Identifiable, Codable {
    let id = UUID()
    let galaxyObjectID: String
    var decision: Decision
    var notes: String
    var lastModified: Date
    
    enum Decision: String, CaseIterable, Codable {
        case notInspected = "Not Inspected"
        case keep = "Keep"
        case undecided = "Undecided"
        case remove = "Remove"
        
        var color: Color {
            switch self {
            case .notInspected: return .gray
            case .keep: return .green
            case .undecided: return .yellow
            case .remove: return .red
            }
        }
    }
}

// MARK: - Data Manager

@MainActor
class GalaxyDataManager: ObservableObject {
    @Published var galaxies: [Galaxy] = []
    @Published var annotations: [String: Annotation] = [:] // keyed by galaxy objectID
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var hasUnsavedChanges = false
    @Published var lastSaveTime: Date?
    @Published var currentAnnotationFileURL: URL? = nil  // Tracks user's JSON file

    init() {
        // No automatic loading - user manages their own annotation files
    }
    
    func loadCSV(from url: URL) {
        // Clear existing annotations when loading new CSV
        annotations = [:]
        currentAnnotationFileURL = nil
        hasUnsavedChanges = false

        isLoading = true
        errorMessage = nil

        Task {
            do {
                let content = try String(contentsOf: url)
                let parsedGalaxies = try parseCSV(content)
                
                self.galaxies = parsedGalaxies
                self.isLoading = false
            } catch {
                self.errorMessage = "Failed to load CSV: \(error.localizedDescription)"
                self.isLoading = false
            }
        }
    }
    
    private func parseCSV(_ content: String) throws -> [Galaxy] {
        let lines = content.components(separatedBy: .newlines).filter { !$0.isEmpty }
        guard let headerLine = lines.first else { return [] }
        
        let headers = headerLine.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        var galaxies: [Galaxy] = []
        
        for line in lines.dropFirst() {
            let values = line.components(separatedBy: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard values.count == headers.count else { continue }
            
            var galaxyData: [String: String] = [:]
            for (header, value) in zip(headers, values) {
                galaxyData[header] = value.isEmpty ? nil : value
            }
            
            let galaxy = Galaxy(
                objectID: galaxyData["id"] ?? "",
                ra: Double(galaxyData["ra"] ?? "") ?? 0.0,
                dec: Double(galaxyData["dec"] ?? "") ?? 0.0,
                redshift: Double(galaxyData["zbest"] ?? ""),
                Muv: Double(galaxyData["Muv"] ?? ""),
                tile: galaxyData["tile"],
                chi2: Double(galaxyData["chi2"] ?? ""),
                Sz: Int(galaxyData["Sz"] ?? ""),
                Pzgtr7: Double(galaxyData["Pzgtr7"] ?? ""),
                delta_chi2: Double(galaxyData["delta_chi2"] ?? ""),
                beta: Double(galaxyData["beta"] ?? ""),
                pdfPath: galaxyData["pdf_path"]
            )
            
            galaxies.append(galaxy)
        }
        
        return galaxies
    }
    
    func updateAnnotation(for galaxy: Galaxy, decision: Annotation.Decision, notes: String) {
        // Don't create annotation for "Not Inspected" with empty notes
        if decision == .notInspected && notes.isEmpty {
            // If there was an existing annotation, remove it
            if annotations[galaxy.objectID] != nil {
                objectWillChange.send() // Notify views of change
                annotations.removeValue(forKey: galaxy.objectID)
                hasUnsavedChanges = true
                print("Removed annotation for \(galaxy.objectID) - reset to Not Inspected")
            }
            return
        }
        
        let existingAnnotation = annotations[galaxy.objectID]
        
        // Check if anything actually changed
        if existingAnnotation?.decision == decision && existingAnnotation?.notes == notes {
            return // No changes, don't trigger save
        }
        
        // Notify views that we're about to change
        objectWillChange.send()
        
        // Create new annotation
        let newAnnotation = Annotation(
            galaxyObjectID: galaxy.objectID,
            decision: decision,
            notes: notes,
            lastModified: Date()
        )
        
        annotations[galaxy.objectID] = newAnnotation
        hasUnsavedChanges = true

        print("Updated annotation for \(galaxy.objectID): \(decision.rawValue), notes: \(notes.prefix(50))...")
    }
    
    func getAnnotation(for galaxy: Galaxy) -> Annotation? {
        return annotations[galaxy.objectID]
    }
    
    // Load annotations from user-selected JSON file (with CSV validation)
    func loadAnnotationsFromFile(_ url: URL) throws {
        let data = try Data(contentsOf: url)
        let loadedAnnotations = try JSONDecoder().decode([Annotation].self, from: data)

        // Only load annotations that match current CSV object IDs
        let validObjectIDs = Set(galaxies.map { $0.objectID })
        annotations = Dictionary(uniqueKeysWithValues:
            loadedAnnotations
                .filter { validObjectIDs.contains($0.galaxyObjectID) }
                .map { ($0.galaxyObjectID, $0) }
        )

        currentAnnotationFileURL = url
        hasUnsavedChanges = false
        lastSaveTime = Date()
    }

    // Get annotations filtered to current CSV (for saving)
    func getValidAnnotationsForExport() -> [Annotation] {
        let validObjectIDs = Set(galaxies.map { $0.objectID })
        return annotations.values.filter {
            validObjectIDs.contains($0.galaxyObjectID)
        }
    }

    // Save to current file (if one exists)
    func saveToCurrentFile() throws {
        guard let url = currentAnnotationFileURL else {
            throw NSError(domain: "Inspector", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "No file selected"])
        }
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        let data = try encoder.encode(getValidAnnotationsForExport())
        try data.write(to: url)
        hasUnsavedChanges = false
        lastSaveTime = Date()
    }
}

// MARK: - Main App Structure

@main
struct JWSTGalaxyReviewerApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Load CSV...") {
                    // Handle loading CSV
                }
                .keyboardShortcut("o")
            }
        }
    }
}

// MARK: - Main Content View

struct ContentView: View {
    @StateObject private var dataManager = GalaxyDataManager()
    @State private var selectedGalaxy: Galaxy?
    @State private var searchText = ""
    @State private var filterByDecision: Annotation.Decision?
    @State private var sortOrder: [KeyPathComparator<Galaxy>] = []
    @State private var showingFileImporter = false
    @State private var showingAnnotationExporter = false
    @State private var showingCSVExporter = false
    @State private var showingAnnotationImporter = false
    @State private var showingUnsavedChangesAlert = false
    @State private var visibleColumns: Set<String> = [
        "Object ID", "RA", "Dec", "z", "Muv", "Decision"
    ]
    
    var filteredAndSortedGalaxies: [Galaxy] {
        var filtered = dataManager.galaxies
        
        // Apply search filter
        if !searchText.isEmpty {
            filtered = filtered.filter { galaxy in
                galaxy.objectID.localizedCaseInsensitiveContains(searchText) ||
                galaxy.tile?.localizedCaseInsensitiveContains(searchText) == true
            }
        }
        
        // Apply decision filter
        if let decision = filterByDecision {
            filtered = filtered.filter { galaxy in
                let annotation = dataManager.getAnnotation(for: galaxy)
                if decision == .notInspected {
                    return annotation == nil
                } else {
                    return annotation?.decision == decision
                }
            }
        }
        
        // Apply sorting
        if !sortOrder.isEmpty {
            filtered.sort(using: sortOrder)
        }
        
        return filtered
    }
    
    var body: some View {
        NavigationSplitView {
            VStack {
                // Controls
                HStack {
                    Button("Load CSV") {
                        if dataManager.hasUnsavedChanges {
                            showingUnsavedChangesAlert = true
                        } else {
                            openCSVFileNative()
                        }
                    }

                    Spacer()

                    Button("Load Notes...") {
                        showingAnnotationImporter = true
                    }
                    .disabled(dataManager.galaxies.isEmpty)

                    if dataManager.currentAnnotationFileURL != nil {
                        Button("Save Notes") {
                            try? dataManager.saveToCurrentFile()
                        }
                    }

                    Button("Save Notes As...") {
                        showingAnnotationExporter = true
                    }
                    .disabled(dataManager.galaxies.isEmpty)

                    Divider()
                        .frame(height: 20)
                    
                    Menu("Columns") {
                        Toggle("Object ID", isOn: Binding(
                            get: { visibleColumns.contains("Object ID") },
                            set: { visibleColumns.update(with: "Object ID", isOn: $0) }
                        ))
                        Toggle("RA", isOn: Binding(
                            get: { visibleColumns.contains("RA") },
                            set: { visibleColumns.update(with: "RA", isOn: $0) }
                        ))
                        Toggle("Dec", isOn: Binding(
                            get: { visibleColumns.contains("Dec") },
                            set: { visibleColumns.update(with: "Dec", isOn: $0) }
                        ))
                        Divider()
                        Toggle("Tile", isOn: Binding(
                            get: { visibleColumns.contains("Tile") },
                            set: { visibleColumns.update(with: "Tile", isOn: $0) }
                        ))
                        Divider()
                        Toggle("z", isOn: Binding(
                            get: { visibleColumns.contains("z") },
                            set: { visibleColumns.update(with: "z", isOn: $0) }
                        ))
                        Toggle("Muv", isOn: Binding(
                            get: { visibleColumns.contains("Muv") },
                            set: { visibleColumns.update(with: "Muv", isOn: $0) }
                        ))
                        Toggle("χ²", isOn: Binding(
                            get: { visibleColumns.contains("χ²") },
                            set: { visibleColumns.update(with: "χ²", isOn: $0) }
                        ))
                        Toggle("Sz", isOn: Binding(
                            get: { visibleColumns.contains("Sz") },
                            set: { visibleColumns.update(with: "Sz", isOn: $0) }
                        ))
                        Toggle("P(z>7)", isOn: Binding(
                            get: { visibleColumns.contains("P(z>7)") },
                            set: { visibleColumns.update(with: "P(z>7)", isOn: $0) }
                        ))
                        Toggle("Δχ²", isOn: Binding(
                            get: { visibleColumns.contains("Δχ²") },
                            set: { visibleColumns.update(with: "Δχ²", isOn: $0) }
                        ))
                        Toggle("β", isOn: Binding(
                            get: { visibleColumns.contains("β") },
                            set: { visibleColumns.update(with: "β", isOn: $0) }
                        ))
                        Divider()
                        Toggle("Decision", isOn: Binding(
                            get: { visibleColumns.contains("Decision") },
                            set: { visibleColumns.update(with: "Decision", isOn: $0) }
                        ))
                    }
                }
                .padding()
                
                // Filters and Search
                HStack {
                    TextField("Search galaxies...", text: $searchText)
                        .textFieldStyle(RoundedBorderTextFieldStyle())
                    
                    Picker("Filter", selection: $filterByDecision) {
                        Text("All").tag(Optional<Annotation.Decision>.none)
                        ForEach(Annotation.Decision.allCases, id: \.self) { decision in
                            HStack {
                                Circle()
                                    .fill(decision.color)
                                    .frame(width: 8, height: 8)
                                Text(decision.rawValue)
                            }
                            .tag(Optional(decision))
                        }
                    }
                    .frame(width: 100)
                }
                .padding(.horizontal)
                
                // Galaxy List
                if dataManager.isLoading {
                    ProgressView("Loading galaxies...")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if dataManager.galaxies.isEmpty {
                    Text("No galaxies loaded.\nUse 'Load CSV' to get started.")
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    GalaxyListView(
                        galaxies: filteredAndSortedGalaxies,
                        selectedGalaxy: $selectedGalaxy,
                        dataManager: dataManager,
                        sortOrder: $sortOrder,
                        visibleColumns: $visibleColumns
                    )
                }
            }
            .navigationTitle("JWST Galaxies (\(filteredAndSortedGalaxies.count))")
            .toolbar {
                ToolbarItem(placement: .status) {
                    HStack(spacing: 12) {
                        if let fileURL = dataManager.currentAnnotationFileURL {
                            Text(fileURL.lastPathComponent)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }

                        if dataManager.hasUnsavedChanges {
                            Label("Unsaved changes", systemImage: "circle.fill")
                                .foregroundColor(.orange)
                                .font(.caption)
                        } else if dataManager.lastSaveTime != nil {
                            Label("Saved", systemImage: "checkmark.circle")
                                .foregroundColor(.secondary)
                                .font(.caption)
                        }

                        Divider()
                            .frame(height: 12)

                        Text("\(dataManager.annotations.count) annotations")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        } detail: {
            if let galaxy = selectedGalaxy {
                GalaxyDetailView(galaxy: galaxy, dataManager: dataManager)
            } else {
                Text("Select a galaxy to view details")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            // No longer auto-saving to hidden cache
            // User is responsible for saving to their chosen file
        }
        .fileImporter(
            isPresented: $showingFileImporter,
            allowedContentTypes: [.commaSeparatedText, .plainText, .text],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let files):
                if let url = files.first {
                    dataManager.loadCSV(from: url)
                }
            case .failure(let error):
                dataManager.errorMessage = error.localizedDescription
            }
        }
        .fileExporter(
            isPresented: $showingAnnotationExporter,
            document: AnnotationDocument(annotations: dataManager.getValidAnnotationsForExport()),
            contentType: .json,
            defaultFilename: "notes"
        ) { result in
            if case .success(let url) = result {
                dataManager.currentAnnotationFileURL = url
                dataManager.hasUnsavedChanges = false
                dataManager.lastSaveTime = Date()
            }
        }
        .fileImporter(
            isPresented: $showingAnnotationImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let files):
                if let url = files.first {
                    do {
                        try dataManager.loadAnnotationsFromFile(url)
                    } catch {
                        dataManager.errorMessage = "Failed to load notes: \(error.localizedDescription)"
                    }
                }
            case .failure(let error):
                dataManager.errorMessage = error.localizedDescription
            }
        }
        .alert("Error", isPresented: .constant(dataManager.errorMessage != nil)) {
            Button("OK") {
                dataManager.errorMessage = nil
            }
        } message: {
            Text(dataManager.errorMessage ?? "")
        }
        .alert("Unsaved Changes", isPresented: $showingUnsavedChangesAlert) {
            Button("Discard Changes", role: .destructive) {
                openCSVFileNative()
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("You have unsaved annotation changes. Loading a new CSV will discard them.")
        }
    }
    
    // MARK: - Helper Methods
    private func openCSVFileNative() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .plainText, .text]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        panel.prompt = "Choose CSV File"
        panel.message = "Select a CSV file containing galaxy data"
        
        let response = panel.runModal()
        if response == .OK, let url = panel.url {
            dataManager.loadCSV(from: url)
        }
    }
}



// MARK: - Galaxy List View

struct GalaxyListView: View {
    let galaxies: [Galaxy]
    @Binding var selectedGalaxy: Galaxy?
    let dataManager: GalaxyDataManager
    @Binding var sortOrder: [KeyPathComparator<Galaxy>]
    @Binding var visibleColumns: Set<String>
    @State private var sortedGalaxies: [Galaxy] = []
    
    // Convert Galaxy? to Set<Galaxy.ID> for Table selection
    private var selectedGalaxyID: Binding<Set<Galaxy.ID>> {
        Binding(
            get: {
                if let galaxy = selectedGalaxy {
                    return Set([galaxy.id])
                }
                return Set()
            },
            set: { newSelection in
                if let selectedID = newSelection.first {
                    selectedGalaxy = galaxies.first { $0.id == selectedID }
                } else {
                    selectedGalaxy = nil
                }
            }
        )
    }
    
    
    var body: some View {
        VStack(spacing: 0) {
            Table(galaxies, selection: selectedGalaxyID, sortOrder: $sortOrder) {
            // Group 1: Basic info columns
            // Object ID column
            if visibleColumns.contains("Object ID") {
                TableColumn("ID", value: \.objectID)
                    .width(min: 80, ideal: 100, max: 150)
            }
        
            // RA column
            if visibleColumns.contains("RA") {
                TableColumn("RA", value: \.raFormatted)
                    .width(min: 60, ideal: 80, max: 100)
            }
            
            // Dec column
            if visibleColumns.contains("Dec") {
                TableColumn("Dec", value: \.decFormatted)
                    .width(min: 60, ideal: 80, max: 100)
            }
            
            if visibleColumns.contains("z") {
                TableColumn("z", value: \.redshiftFormatted)
                    .width(min: 50, ideal: 60, max: 80)
            }
            
            if visibleColumns.contains("Muv") {
                TableColumn("Muv", value: \.muvFormatted)
                    .width(min: 50, ideal: 60, max: 80)
            }
            
            if visibleColumns.contains("β") {
                TableColumn("β", value:\.betaFormatted)
                    .width(min: 50, ideal: 60, max: 80)
            }

            if visibleColumns.contains("P(z>7)") {
                TableColumn("P(z>7)", value: \.pzgtr7Formatted)
                    .width(min: 60, ideal: 70, max: 90)
            }

            if visibleColumns.contains("Δχ²") {
                TableColumn("Δχ²", value:\.deltaChi2Formatted)
                    .width(min: 50, ideal: 60, max: 80)
            }

            // Group 2: Physical properties
            Group {

                
                if visibleColumns.contains("Tile") {
                    TableColumn("Tile", value: \Galaxy.tileFormatted)
                        .width(min: 60, ideal: 80, max: 100)
                }

                
                if visibleColumns.contains("χ²") {
                    TableColumn("χ²", value: \Galaxy.chi2Formatted)
                        .width(min: 50, ideal: 60, max: 80)
                }

                if visibleColumns.contains("Sz") {
                    TableColumn("Sz", value: \Galaxy.szFormatted)
                        .width(min: 40, ideal: 50, max: 70)
                }

            
            }
            
            // Decision column
            if visibleColumns.contains("Decision") {
                TableColumn("Decision") { galaxy in
                    HStack {
                        Circle()
                            .fill(dataManager.getAnnotation(for: galaxy)?.decision.color ?? Annotation.Decision.notInspected.color)
                            .frame(width: 8, height: 8)
                        Text(dataManager.getAnnotation(for: galaxy)?.decision.rawValue ?? Annotation.Decision.notInspected.rawValue)
                            .font(.caption)
                    }
                }
                .width(min: 90, ideal: 100, max: 120)
            }
            }
            .typeSelectEquivalent("") // Disable type-to-select behavior so keyboard shortcuts work correctly
        }
        .focusable() // Make the container focusable to capture keyboard events
//        .onAppear {
//                   sortedGalaxies = galaxies
//               }
//       .onChange(of: galaxies) { newGalaxies in
//           sortedGalaxies = newGalaxies
//           sortCurrent()
//       }
//       .onChange(of: sortOrder) { _ in
//           sortCurrent()
//       }
       
   }
   
   private func sortCurrent() {
       // Requires import Algorithms
       sortedGalaxies.sort(using: sortOrder)
   }
}

// MARK: - Galaxy Detail View

struct GalaxyDetailView: View {
    let galaxy: Galaxy
    let dataManager: GalaxyDataManager
    
    // Track which galaxy's data is currently loaded to prevent cross-contamination
    @State private var loadedGalaxyID: UUID?
    @State private var currentDecision: Annotation.Decision = .undecided
    @State private var currentNotes: String = ""
    @State private var notesAutosaveTimer: Timer?
    
    var body: some View {
        contentView
            .navigationTitle(galaxy.objectID)
            .task(id: galaxy.id) {
                await loadGalaxyData()
            }
            .background {
                // Hidden buttons to handle keyboard shortcuts with Command modifier
                Group {
                    Button("") {
                        handleKeyboardShortcut(for: .remove)
                    }
                    .keyboardShortcut("r", modifiers: .command)
                    
                    Button("") {
                        handleKeyboardShortcut(for: .undecided)
                    }
                    .keyboardShortcut("u", modifiers: .command)
                    
                    Button("") {
                        handleKeyboardShortcut(for: .keep)
                    }
                    .keyboardShortcut("k", modifiers: .command)
                }
                .hidden()
                .id(galaxy.id)  // Force recreation when galaxy changes
            }
            .onDisappear {
                // Save any pending changes when navigating away
                if loadedGalaxyID == galaxy.id {
                    saveAnnotation(decision: currentDecision, notes: currentNotes, immediate: true)
                }
                notesAutosaveTimer?.invalidate()
            }
    }
    
    @ViewBuilder
    private var contentView: some View {
        VSplitView {
            pdfViewer
            bottomPanel
        }
    }
    
    @ViewBuilder
    private var pdfViewer: some View {
        VStack {
            if let pdfPath = galaxy.pdfPath, !pdfPath.isEmpty {
                PDFViewerWrapper(pdfPath: pdfPath)
            } else {
                Text("No PDF available for this galaxy")
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(minHeight: 400)
        .layoutPriority(1)
    }
    
    @ViewBuilder
    private var bottomPanel: some View {
        HStack(alignment: .top, spacing: 16) {
            galaxyInfoPanel
            annotationPanel
        }
        .padding(16)
        .frame(minHeight: 250, idealHeight: 300, maxHeight: 400)
    }
    
    @ViewBuilder
    private var galaxyInfoPanel: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 4) {
                InfoRow(label: "Object ID", value: galaxy.objectID)
                InfoRow(label: "RA", value: galaxy.raFormatted)
                InfoRow(label: "Dec", value: galaxy.decFormatted)
                
                if galaxy.tile != nil {
                    InfoRow(label: "Tile", value: galaxy.tileFormatted)
                }
                
                if galaxy.redshift != nil {
                    InfoRow(label: "Redshift (z)", value: galaxy.redshiftFormatted)
                }
                
                if galaxy.Muv != nil {
                    InfoRow(label: "Muv", value: galaxy.muvFormatted)
                }
                
                if galaxy.chi2 != nil {
                    InfoRow(label: "χ²", value: galaxy.chi2Formatted)
                }
                
                if galaxy.Sz != nil {
                    InfoRow(label: "Sz", value: galaxy.szFormatted)
                }
                
                if galaxy.Pzgtr7 != nil {
                    InfoRow(label: "P(z>7)", value: galaxy.pzgtr7Formatted)
                }
                
                if galaxy.delta_chi2 != nil {
                    InfoRow(label: "Δχ²", value: galaxy.deltaChi2Formatted)
                }
                
                if galaxy.beta != nil {
                    InfoRow(label: "β", value: galaxy.betaFormatted)
                }
            }
            .padding(8)
        }
        .frame(maxWidth: .infinity)
    }
    
    @ViewBuilder
    private var annotationPanel: some View {
        GroupBox {
            if loadedGalaxyID == galaxy.id {
                annotationControls
            } else {
                loadingView
            }
        }
        .frame(maxWidth: .infinity)
    }
    
    @ViewBuilder
    private var annotationControls: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Annotation")
                .font(.headline)
                .padding(.bottom, 4)
            
            decisionPicker
            notesEditor
            saveStatus
            
            if let annotation = dataManager.getAnnotation(for: galaxy) {
                Text("Last modified: \(annotation.lastModified, formatter: dateFormatter)")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(12)
    }
    
    @ViewBuilder
    private var decisionPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Decision")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                Spacer()
                Text("Shortcuts: ⌘R • ⌘U • ⌘K")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .opacity(0.7)
            }
            
            Picker("", selection: $currentDecision) {
                ForEach(Annotation.Decision.allCases, id: \.self) { decision in
                    HStack {
                        Circle()
                            .fill(decision.color)
                            .frame(width: 10, height: 10)
                        Text(decision.rawValue)
                    }
                    .tag(decision)
                }
            }
            .pickerStyle(SegmentedPickerStyle())
            .disabled(loadedGalaxyID != galaxy.id)  // Disable during loading
            .onChange(of: currentDecision) { _, newValue in
                // Only save if we're not in a loading state
                if loadedGalaxyID == galaxy.id {
                    saveAnnotation(decision: newValue, notes: currentNotes)
                }
            }
        }
    }
    
    @ViewBuilder
    private var notesEditor: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notes")
                .font(.headline)
            TextEditor(text: $currentNotes)
                .frame(minHeight: 100)
                .padding(8)
                .font(.body)
                .background(Color(NSColor.textBackgroundColor))
                .cornerRadius(8)
                .overlay(
                    RoundedRectangle(cornerRadius: 8)
                        .stroke(Color.gray.opacity(0.2), lineWidth: 1)
                )
                .disabled(loadedGalaxyID != galaxy.id)  // Disable during loading
                .onChange(of: currentNotes) { _, _ in
                    // Only schedule autosave if we're not in a loading state
                    if loadedGalaxyID == galaxy.id {
                        scheduleNotesAutosave()
                    }
                }
        }
    }
    
    @ViewBuilder
    private var saveStatus: some View {
        HStack {
            if dataManager.hasUnsavedChanges {
                Label("Unsaved changes", systemImage: "circle.fill")
                    .foregroundColor(.orange)
                    .font(.caption)
            } else if dataManager.lastSaveTime != nil {
                Label("All changes saved", systemImage: "checkmark.circle")
                    .foregroundColor(.green)
                    .font(.caption)
            }
            Spacer()
        }
    }
    
    @ViewBuilder
    private var loadingView: some View {
        VStack {
            Spacer()
            ProgressView("Loading galaxy data...")
                .progressViewStyle(CircularProgressViewStyle())
            Spacer()
        }
        .frame(maxWidth: .infinity, minHeight: 200)
    }
    
    private func handleKeyboardShortcut(for decision: Annotation.Decision) {
        // Only handle shortcuts if we've loaded the current galaxy's data
        guard loadedGalaxyID == galaxy.id else { return }
        
        currentDecision = decision
        saveAnnotation(decision: currentDecision, notes: currentNotes)
    }
    
    @MainActor
    private func loadGalaxyData() async {
        // Save previous galaxy if needed (only if we had loaded data for it)
        if let previousGalaxyID = loadedGalaxyID, previousGalaxyID != galaxy.id {
            // Find the previous galaxy in the data manager and save its state
            if let previousGalaxy = dataManager.galaxies.first(where: { $0.id == previousGalaxyID }) {
                dataManager.updateAnnotation(
                    for: previousGalaxy,
                    decision: currentDecision,
                    notes: currentNotes
                )
            }
        }
        
        // Cancel any pending autosave
        notesAutosaveTimer?.invalidate()
        
        // Clear loaded galaxy ID to indicate loading state
        loadedGalaxyID = nil
        
        // Small delay to ensure UI updates
        try? await Task.sleep(nanoseconds: 50_000_000) // 50ms
        
        // Load new galaxy data
        if let annotation = dataManager.getAnnotation(for: galaxy) {
            currentDecision = annotation.decision
            currentNotes = annotation.notes
            print("Loaded annotation for \(galaxy.objectID): \(annotation.decision.rawValue)")
        } else {
            currentDecision = .notInspected
            currentNotes = ""
            print("No annotation found for \(galaxy.objectID), setting to Not Inspected")
        }
        
        // Mark this galaxy as loaded
        loadedGalaxyID = galaxy.id
    }
    
    private func saveAnnotation(decision: Annotation.Decision, notes: String, immediate: Bool = false) {
        // Only save if we're working with the loaded galaxy to prevent cross-contamination
        guard loadedGalaxyID == galaxy.id else {
            print("Warning: Attempted to save annotation for galaxy \(galaxy.objectID) but loaded galaxy ID doesn't match")
            return
        }

        dataManager.updateAnnotation(
            for: galaxy,
            decision: decision,
            notes: notes
        )
        // Note: immediate parameter kept for API compatibility but no longer forces save to disk
        // User must explicitly save using Save Notes button
    }
    
    private func scheduleNotesAutosave() {
        notesAutosaveTimer?.invalidate()
        
        notesAutosaveTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: false) { _ in
            self.saveAnnotation(decision: self.currentDecision, notes: self.currentNotes)
        }
    }
}

// MARK: - Helper Views

struct InfoRow: View {
    let label: String
    let value: String
    let isEven: Bool = false
    
    var body: some View {
        HStack {
            Text(label)
                .font(.system(size: 13))
                .foregroundColor(.secondary)
                .frame(minWidth: 120, alignment: .leading)
            
            Text(value)
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(.primary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 3)
        .background(isEven ? Color.gray.opacity(0.05) : Color.clear)
        .cornerRadius(4)
    }
}

struct PDFViewerWrapper: NSViewRepresentable {
    let pdfPath: String
    
    func makeNSView(context: Context) -> PDFView {
        let pdfView = PDFView()
        pdfView.autoScales = true
        return pdfView
    }
    
    func updateNSView(_ nsView: PDFView, context: Context) {
        // Try to load the PDF from the path
        let url = URL(fileURLWithPath: pdfPath)
        if let document = PDFDocument(url: url) {
            nsView.document = document
        }
    }
}

// MARK: - Document Types for Export

struct AnnotationDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }
    
    let annotations: [Annotation]
    
    init(annotations: [Annotation]) {
        self.annotations = annotations
    }
    
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.annotations = try JSONDecoder().decode([Annotation].self, from: data)
    }
    
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        let data = try JSONEncoder().encode(annotations)
        return FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - Utilities

private let dateFormatter: DateFormatter = {
    let formatter = DateFormatter()
    formatter.dateStyle = .short
    formatter.timeStyle = .short
    return formatter
}()

private let relativeDateFormatter: RelativeDateTimeFormatter = {
    let formatter = RelativeDateTimeFormatter()
    formatter.unitsStyle = .short
    return formatter
}()

// MARK: - Extensions

extension Set where Element == String {
    mutating func update(with element: Element, isOn: Bool) {
        if isOn {
            insert(element)
        } else {
            remove(element)
        }
    }
}
