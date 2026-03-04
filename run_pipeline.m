% run_pipeline.m - Run the full MRCP analysis pipeline
%
% STEP 1: Run STEP1.m to load CSV data, select EMG onsets, preprocess EEG,
%         and save a *Step2.mat file.
% STEP 2: Run MRCP_EpochReviewerNew to load the *Step2.mat files and
%         review/exclude epochs in a GUI.
%
% Usage:
%   1. Run this script
%   2. Follow the prompts for each step

%% Setup paths
setup;

%% STEP 1 - EMG Onset Detection & EEG Preprocessing
fprintf('\n========== STEP 1: EMG Onset Detection & EEG Preprocessing ==========\n');
fprintf('This will:\n');
fprintf('  - Ask if this is a resting file\n');
fprintf('  - Ask for a time window (e.g. -2,3)\n');
fprintf('  - Open a file dialog to select a CSV file\n');
fprintf('  - Display EMG with triggers for interactive onset selection\n');
fprintf('  - Preprocess EEG and save a *Step2.mat file\n\n');

response = input('Run STEP 1? (Y/N): ', 's');
if upper(response) == 'Y'
    STEP1;
    fprintf('\nSTEP 1 complete. Step2.mat file saved.\n');
else
    fprintf('Skipping STEP 1.\n');
end

%% STEP 2 - MRCP Epoch Reviewer GUI
fprintf('\n========== STEP 2: MRCP Epoch Reviewer ==========\n');
fprintf('This will open the MRCP Epoch Reviewer GUI.\n');
fprintf('  - Load a folder containing *Step2.mat files\n');
fprintf('  - Review epochs, exclude bad ones, view averages\n');
fprintf('  - Save review results and average MRCPs\n\n');

response = input('Run STEP 2? (Y/N): ', 's');
if upper(response) == 'Y'
    MRCP_EpochReviewerNew;
    fprintf('MRCP Epoch Reviewer launched.\n');
else
    fprintf('Skipping STEP 2.\n');
end
