# Inspector

A simple macOS app for quickly inspecting photometric-redshift selected galaxy samples.

## Features

- Load a catalog in CSV format (specific columns required)
- Display associated PDF SED plots for each object (uses SwiftUI PDFKit for smooth, native PDF rendering)
- Filter and sort galaxies by various criteria
- Annotate each object with decisions (⌘K Keep, ⌘U Undecided, ⌘R Remove) and notes
- Export/import annotations as JSON files

## Download

Download the latest release from the [Releases page](../../releases).

### First-Time Setup (Gatekeeper)

Since the app isn't notarized, macOS will show a security warning. To open it:

1. **Right-click** (or Control-click) on `Inspector.app`
2. Select **"Open"** from the context menu
3. Confirm **"Open"** in the security dialog

This only needs to be done once.

## Usage

### Basic Workflow

1. **Load CSV**: Click "Load CSV" to import a galaxy catalog
2. **Review**: Select galaxies from the list to view their details and PDFs
3. **Annotate**: Set decisions (Keep/Remove/Undecided) and add notes
4. **Save**: Click "Save Notes As..." to export annotations to a JSON file

### Resuming Work

1. Load your CSV file
2. Click "Load Notes..." to import your previous annotations
3. Continue annotating
4. Click "Save Notes" to save to the same file (or "Save Notes As..." for a new file)

### CSV Format

Your CSV should include an `id` column for object identification. Supported columns:

| Column | Description |
|--------|-------------|
| `id` | Object ID (required) |
| `ra` | Right ascension |
| `dec` | Declination |
| `zbest` | Redshift |
| `Muv` | UV magnitude |
| `tile` | Tile |
| `pdf_path` | Absolute path to associated PDF SED plot on disk |

Additional columns (`chi2`, `Sz`, `Pzgtr7`, `delta_chi2`, `beta`) are also supported.

## Building from Source

Requires Xcode and macOS 15.2+.

```bash
git clone https://github.com/hollisakins/Inspector.git
cd Inspector
xcodebuild -project Inspector.xcodeproj -scheme Inspector build
open ~/Library/Developer/Xcode/DerivedData/Inspector-*/Build/Products/Release/Inspector.app
```

## License

MIT License
