# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a macOS SwiftUI application called "Inspector" (originally "JWSTGalaxyReviewerApp") for reviewing and annotating galaxy data from JWST observations. The app allows astronomers to:

- Load galaxy data from CSV files
- View galaxy information and associated PDF documents
- Annotate galaxies with decisions (Keep/Remove/Undecided) and notes
- Export/import annotation data
- Filter and sort galaxies by various criteria

## Build and Run Commands

```bash
# Build the project
xcodebuild -project Inspector.xcodeproj -scheme Inspector build

# Build and run tests
xcodebuild -project Inspector.xcodeproj -scheme Inspector test

# Run unit tests only
xcodebuild -project Inspector.xcodeproj -scheme InspectorTests test

# Run UI tests only  
xcodebuild -project Inspector.xcodeproj -scheme InspectorUITests test

# Clean build folder
xcodebuild -project Inspector.xcodeproj clean
```

Alternatively, open `Inspector.xcodeproj` in Xcode for GUI-based development.

## Architecture

### Core Components

- **GalaxyDataManager**: `@MainActor` ObservableObject that handles data persistence, CSV parsing, and annotation management. Stores annotations in Application Support directory.

- **Galaxy**: Core data model with astronomical properties (RA, Dec, redshift, magnitude, stellar mass, SFR, morphology) and optional PDF path.

- **Annotation**: Decision tracking model with Keep/Remove/Undecided states, notes, and timestamps.

### Key Views

- **ContentView**: Main app interface with navigation split view, galaxy list, search/filtering, and file operations
- **GalaxyListView**: Table-based galaxy browser with sortable columns 
- **GalaxyDetailView**: Split detail view showing galaxy properties and PDF viewer
- **PDFViewerWrapper**: NSViewRepresentable wrapper for PDFKit integration

### Data Flow

1. CSV files are parsed into Galaxy objects using custom CodingKeys
2. Annotations are persisted as JSON in ~/Library/Application Support/JWSTGalaxyReviewer/
3. Galaxy list supports real-time filtering by search text and annotation decisions
4. PDF documents are loaded from file paths specified in galaxy data

## Platform Requirements

- **Target**: macOS 15.2+
- **Language**: Swift 5.0
- **Framework**: SwiftUI with AppKit integration (NSOpenPanel, PDFKit)
- **Deployment**: Automatic code signing

## Testing

The project includes:
- Unit tests in `InspectorTests/` using Swift Testing framework
- UI tests in `InspectorUITests/` for end-to-end testing

Test files use the `@testable import Inspector` pattern for accessing internal APIs.