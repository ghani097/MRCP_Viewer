% load_Caroline_Data.m - Load CSVs from Caroline_Data and save as .mat files
%
% For each CSV in Caroline_Data/:
%   - Loads raw data via loadWiBCIData_UG (cumsum decoding, gap filling)
%   - Extracts EEG channels (cols 4-16) and EMG channels (cols 17-18)
%   - Saves a .mat file with the same base name containing:
%       channelData  - full decoded data matrix (samples x channels)
%       EEG          - EEG data matrix (samples x 13)
%       EMG          - EMG data matrix (samples x 2)
%       fs           - sampling frequency (250 Hz)
%       channels     - struct with names and column indices

setup;

csvDir = uigetdir(pwd, 'Select folder containing CSV files');
if isequal(csvDir, 0)
    disp('No folder selected. Aborted.');
    return;
end

csvFiles = dir(fullfile(csvDir, '*.csv'));

if isempty(csvFiles)
    error('No CSV files found in %s', csvDir);
end

fprintf('Found %d CSV file(s) in Caroline_Data.\n\n', length(csvFiles));

for k = 1:length(csvFiles)
    csvPath = fullfile(csvDir, csvFiles(k).name);
    [~, baseName, ~] = fileparts(csvFiles(k).name);
    matPath = fullfile(csvDir, [baseName '.mat']);

    fprintf('[%d/%d] Loading: %s\n', k, length(csvFiles), csvFiles(k).name);

    wibcidata = loadWiBCIData_UG(csvPath, 1);

    % EEG channels: columns 4-16 in channelData
    eegCols = 4:16;
    eegNames = {'FP1','FP2','F3','Fz','F4','T3','C3','Cz','C4','T4','P3','Pz','P4'};

    % EMG channels: columns 17-18 in channelData
    emgCols = [17 18];
    emgNames = {'EMG1','EMG2'};

    channelData = wibcidata.channelData;
    EEG = channelData(:, eegCols);
    EMG = channelData(:, emgCols);
    fs  = 250;

    % Channel structure describing all extracted signals
    channels.EEG.data    = EEG;
    channels.EEG.names   = eegNames;
    channels.EEG.cols    = eegCols;
    channels.EMG.data    = EMG;
    channels.EMG.names   = emgNames;
    channels.EMG.cols    = emgCols;
    channels.Trigger     = channelData(:, 23);
    channels.all_names   = [eegNames, emgNames];
    channels.all_cols    = [eegCols, emgCols];

    save(matPath, 'channelData', 'EEG', 'EMG', 'fs', 'channels');
    fprintf('  Saved: %s\n\n', matPath);
end

fprintf('Done. %d file(s) converted.\n', length(csvFiles));
