# MRCP Viewer

A MATLAB pipeline for Movement-Related Cortical Potential (MRCP) analysis. It processes raw WiBCI CSV recordings through EMG onset detection and EEG preprocessing, then provides an interactive GUI for epoch review and MRCP averaging.

## Requirements

- **MATLAB R2020a or later** (uses `movmean`, `fillmissing`, `string` arrays)
- **Signal Processing Toolbox** (for `butter`, `filtfilt`)
- **Statistics and Machine Learning Toolbox** (for `pca`)

## Quick Start

```matlab
% 1. Navigate to the project folder
cd('path/to/MRCP_Viewer')

% 2. Add dependencies to path
setup

% 3. Run the full pipeline
run_pipeline
```

Or run each step individually:

```matlab
setup          % Always run first
STEP1          % Step 1: EMG onset detection & EEG preprocessing
MRCP_EpochReviewerNew  % Step 2: Epoch review GUI
```

## Pipeline Overview

### Step 1: `STEP1.m` — EMG Onset Detection & EEG Preprocessing

This script processes a raw WiBCI CSV file and produces a `.mat` file for Step 2.

**What it does:**

1. **Asks for input parameters:**
   - Whether the file is a resting recording (Y/N)
   - Time window for EMG display (e.g., `-2,3` for 2s before to 3s after trigger)

2. **Loads CSV data** using `loadWiBCIData_UG` (handles WiBCI device format, missing packets)

3. **EMG Processing** (non-resting files only):
   - Extracts EMG channels (ch 17 & 18) and computes bipolar derivation
   - Bandpass filters (10–100 Hz), rectifies, and smooths the EMG
   - Detects trigger events from channel 23
   - Displays EMG segments around each trigger for interactive onset marking:
     - **Left-click** → add onset (green marker)
     - **Right-click** → remove last onset
     - **Enter** → move to next segment

4. **EEG Preprocessing:**
   - Extracts 9 EEG channels (ch 6–8, 10–12, 14–16) and 2 EOG channels (ch 4, 5)
   - Applies low-pass + high-pass filtering via `filterStream`
   - Performs PCA-based EOG artifact correction
   - Applies a Laplacian spatial filter (weighted channel combination)

5. **Saves output** as `<filename>Step2.mat` containing:
   - `FilterData` — preprocessed EEG (Laplacian-filtered, EOG-corrected)
   - `eog_pca` — EOG principal components (used as reference in Step 2)
   - `Trigger` — trigger channel
   - `all_onsets` — manually selected EMG onset indices

### Step 2: `MRCP_EpochReviewerNew.m` — Epoch Review GUI

A figure-based GUI for reviewing MRCP epochs from the Step2.mat files.

**Features:**

| Feature | Description |
|---------|-------------|
| **Folder loading** | Load a folder of `*Step2.mat` files; process them one by one |
| **Type selection** | Choose to epoch around **triggers** or **onsets** (locked after first file) |
| **Time window** | Set custom epoch window (e.g., `-4 4` seconds) |
| **Epoch navigation** | Browse epochs with Previous/Next buttons |
| **Dual-axis display** | Top axis = reference (EOG PCA), Bottom axis = main EEG signal |
| **Epoch exclusion** | Mark bad epochs via checkbox; excluded epochs are omitted from averages |
| **Average overlay** | Toggle average MRCP overlay on individual epochs |
| **Virtual average epoch** | Last epoch (n+1) shows the grand average of all included epochs |
| **Frequency domain** | Toggle between time-domain and power spectral density view |
| **Save & export** | Saves `*_review.mat`, `*_averageMRCP.mat`, and appends to summary CSV/XLSX |

**GUI Layout:**

```
┌─────────────────────┬──────────────────────────────────┐
│  Load Folder...     │   [Reference Epoch Plot]          │
│  ☐ Type=1 (Onsets)  │                                  │
│                     │                                  │
│  Pending Files      │   [Main Epoch Plot]              │
│  ┌──────────────┐   │                                  │
│  │ file1.mat    │   │                                  │
│  │ file2.mat    │   ├──────────────────────────────────┤
│  └──────────────┘   │ [Prev] [Next] [Spectrum]         │
│  Done Files         │ ☐ Exclude  [Show Average]        │
│  ┌──────────────┐   │ Time window: [-3 3]  Epoch: 1/N  │
│  └──────────────┘   │                                  │
│  [Load Selected]    │                                  │
│  [Mark Complete]    │                                  │
└─────────────────────┴──────────────────────────────────┘
```

## Test Data

The `test_data/` folder contains sample WiBCI CSV recordings for testing:

- `02fingertapping.csv` — Finger tapping paradigm
- `02rest.csv` — Resting state recording

**To test the pipeline:**

```matlab
setup
STEP1
% When prompted:
%   - Is this a resting file? → N (for fingertapping) or Y (for rest)
%   - Time range → -2,3
%   - Select a CSV from test_data/
%   - Mark EMG onsets interactively, press Enter when done
% Output: test_data/<filename>Step2.mat

MRCP_EpochReviewerNew
% In the GUI:
%   - Click "Load Folder..." → select test_data/
%   - Select type (triggers or onsets)
%   - Click "Load Selected File"
%   - Review epochs, exclude bad ones
%   - Click "Mark Complete & Save"
```

## Additional Utilities

- `load_Caroline_Data.m` -- batch-load WiBCI CSV files from a selected folder and save matching `.mat` files with extracted EEG / EMG channels
- `MRCP_Christine_Study.m` -- standalone reviewer for Christine's study using direct CSV loading, trigger-locked epochs, and a Cz-centred Laplacian MRCP view

## Project Structure

```
MRCP_Viewer/
├── README.md                    # This file
├── setup.m                      # Adds lib/ to MATLAB path
├── run_pipeline.m               # Runs Step 1 then Step 2 sequentially
├── load_Caroline_Data.m         # CSV-to-MAT helper for Caroline data
├── MRCP_Christine_Study.m       # Alternate CSV-based MRCP reviewer
├── STEP1.m                      # Step 1: EMG onset detection & EEG preprocessing
├── MRCP_EpochReviewerNew.m      # Step 2: Epoch review GUI
├── lib/
│   ├── loadWiBCIData_UG.m       # WiBCI CSV loader (handles missing packets)
│   └── filterStream.m           # Butterworth low-pass + high-pass filter
├── test_data/
│   ├── 02fingertapping.csv      # Sample finger tapping recording
│   └── 02rest.csv               # Sample resting recording
└── .gitignore
```

## Output Files

After running the pipeline, the following files are generated per recording:

| File | Description |
|------|-------------|
| `*Step2.mat` | Preprocessed EEG, EOG PCA, triggers, and onsets |
| `*_review.mat` | Epoch review results (included/excluded epochs, averages) |
| `*_averageMRCP.mat` | Grand average MRCP (time series + metadata) |
| `MRCP_Review_Summary.csv` | Summary table across all files in the folder |
| `MRCP_Review_Summary.xlsx` | Same summary in Excel format |

## License

For research use.
