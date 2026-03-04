close all;
clear all;
clc;


% ==================== User Input: Resting or Active ====================
restingFile = input('Is this a resting file? (Y/N): ', 's');
restingFile = upper(restingFile) == 'Y';

%=======================Add time window===============================

T = input('Enter time range [T1,T2] (e.g. -2,3): ','s'); % get input as string

% Split based on comma
times = str2double(strsplit(T, ','));

% Assign values
T1 = times(1);
T2 = times(2);

% ==================== Step 1: Load CSV Data ====================
[filename, pathname] = uigetfile({'*.csv'}, 'Pick CSV file');
wibcidata = loadWiBCIData_UG(fullfile(pathname, filename), 1);
Trigger = wibcidata.channelData(:, 23);

% ==================== Step 1: Convert to set and Pre-process ====================
% Initialize storage for Onsets and Offsets
all_onsets = [];
all_offsets = [];

%%
if ~restingFile
    % Extract EMG and Trigger channels
    % Adjust channel indices based on your data structure
    EMG_TOP = wibcidata.channelData(:, 17);  % 17 and 18 for fingertapping
    EMG_BOT = wibcidata.channelData(:, 18);  % 5 and 9 for swallowing
    trigger = wibcidata.channelData(:, 23);

    % Combine EMG channels
    EMG_BnT = EMG_BOT - EMG_TOP;

    % Create an EMG structure
    EMG.channelData = EMG_BnT;
    EMG.fs = 250; % Sampling frequency in Hz

    % Process EMG signal
    % Step 1: Bandpass filter (10-100 Hz)
    order = 4;
    fcHigh = 10;
    fcLow = 100;
    [b, a] = butter(order, [fcHigh, fcLow] / (EMG.fs / 2), 'bandpass');
    filteredData = filtfilt(b, a, EMG.channelData);

    % Step 2: Rectify the signal
    emg = abs(filteredData);

    % Step 3: Smooth the rectified signal (moving average)
    windowSize = round(0.1 * EMG.fs); % 100 ms window
    smoothded = movmean(emg, windowSize);

    % ====================== Step 2: Define Sample Vector =========================
    num_samples = length(emg);
    sample_indices = 1:num_samples; % X-axis as sample indices

    % ================== Step 3: Normalize EMG and Trigger Signals ================
    % Normalize EMG Signal
    max_emg = max(abs(emg));
    if max_emg ~= 0
        emg_normalized = emg / max_emg;
    else
        emg_normalized = emg;
        warning('EMG signal has zero maximum value. Normalization skipped for EMG.');
    end

    % Normalize Trigger Signal
    max_trigger = max(trigger);
    if max_trigger ~= 0
        trigger_normalized = trigger / max_trigger;
    else
        trigger_normalized = trigger;
        warning('Trigger signal has zero maximum value. Normalization skipped for Trigger.');
    end

    % ====================== Step 3.1: Detect Trigger Events ====================
    % Detect rising edges in Trigger signal
    threshold = 0.5; % Example threshold; adjust based on your data
    trigger_binary = trigger_normalized > threshold;
    trigger_diff = diff(trigger_binary);
    trigger_indices = find(trigger_diff == 1) + 1; % Indices where Trigger rises

    % Check if triggers are found
    if isempty(trigger_indices)
        error('No trigger events detected. Please check your Trigger signal.');
    end

    % ================== Step 4: Divide Triggers into Segments ===================
    triggers_per_segment = 1;
    num_triggers = length(trigger_indices);
    num_segments = ceil(num_triggers / triggers_per_segment);

    onset_handles = []; % Initialize as an empty array to store plot handles

    % ================== Step 5: Interactive Plotting and Selection ================
    for seg = 1:num_segments
        fprintf('Processing Segment %d/%d...\n', seg, num_segments);

        % Determine trigger indices for this segment
        start_trig = (seg-1)*triggers_per_segment + 1;
        end_trig = min(seg*triggers_per_segment, num_triggers);

        % Get the trigger indices for this segment
        current_triggers = trigger_indices(start_trig:end_trig);

        % Define window for plotting: from first trigger - pre_samples to last trigger + post_samples
        pre_samples = abs(T1 * EMG.fs);  % e.g., 3 seconds before if T1 = -3
        post_samples = abs(T2 * EMG.fs); % e.g., 3 seconds after if T2 = 3

        first_trig = current_triggers(1);
        last_trig = current_triggers(end);

        window_start = first_trig - pre_samples;
        window_start = max(window_start, 1); % Ensure it doesn't go below 1

        window_end = last_trig + post_samples;
        window_end = min(window_end, num_samples); % Ensure it doesn't exceed data length

        % Extract EMG and Trigger data for the window
        emg_window     = emg_normalized(window_start:window_end);
        trigger_window = trigger_normalized(window_start:window_end); %#ok<NASGU> (kept for completeness)
        x_window       = window_start:window_end;                 % sample indices
        t_window       = (x_window - first_trig) / EMG.fs;        % time in seconds, 0 at first trigger

        % Plot EMG signal against time
        figure('Name', sprintf('Segment %d/%d', seg, num_segments), 'NumberTitle', 'off');
        plot(t_window, emg_window, 'b', 'DisplayName', 'EMG');
        hold on;
        ylabel('Normalized EMG Signal');

        % Overlay Trigger as vertical dashed red lines at their time positions
        for trig_idx_i = 1:length(current_triggers)
            trig_idx = current_triggers(trig_idx_i);
            if trig_idx >= window_start && trig_idx <= window_end
                trig_time = (trig_idx - first_trig) / EMG.fs; % time in seconds
                xline(trig_time, 'r--', 'LineWidth', 1.5);     % Trigger as red dashed line
            end
        end

        xlabel('Time (s)');
        title(sprintf('Segment %d: EMG and Trigger Signals', seg));
        legend('EMG', 'Trigger');
        grid on;

        % Optional: force axis to roughly match [T1, T2] in seconds
        % (might be clipped near start/end of recording)
        % xlim([T1 T2]);

        % Initialize variables for this segment
        onsets = [];
        offsets = [];
        state = 'onset'; %#ok<NASGU>

        % Display instructions
        fprintf('Segment %d Instructions:\n', seg);
        fprintf('1. Left-click to add Onset (green).\n');
        fprintf('2. Right-click to remove the last Onset.\n');
        fprintf('3. Press Enter to move to the next segment.\n');

        % Interactive selection loop using time on x-axis, but storing sample indices
        onset_handles = [];

        while true
            [x, ~, button] = ginput(1); % Wait for a mouse click

            if isempty(x)
                disp('Selection finished by pressing Enter.');
                break; % Exit loop if Enter is pressed
            end

            % Right-click: remove last onset
            if button == 3
                if ~isempty(onset_handles)
                    delete(onset_handles(end)); % Remove the last plotted point
                    onsets(end) = [];           % Remove last entry
                    onset_handles(end) = [];    % Remove last handle
                    disp('Last onset removed.');
                else
                    disp('No onsets to remove.');
                end
                continue;
            end

            % Ensure the selected time is within the window time range
            if x < t_window(1) || x > t_window(end)
                disp(['Selected time ', num2str(x), ...
                      ' s is out of the current window range. Please select within [', ...
                      num2str(t_window(1)), ', ', num2str(t_window(end)), '] s.']);
                continue;
            end

            % Convert selected time (x, in seconds) back to sample index
            sample_x = round(x * EMG.fs + first_trig);  % sample index in full EMG signal

            % Store onset as sample index (same as original behavior)
            onsets(end+1) = sample_x;

            % Plot Onset marker at the clicked time
            h = plot(x, 0, 'g-*', 'MarkerSize', 8, 'LineWidth', 2);
            fprintf('Onset added at sample %d (t = %.3f s).\n', sample_x, x);
            onset_handles(end+1) = h; % Store handle of the marker
        end

        % Concatenate the selected Onsets and Offsets to the main arrays
        all_onsets = [all_onsets; onsets(:)];
        all_offsets = [all_offsets; offsets(:)];

        % Close the figure before moving to the next segment
        close;
    end
end


%% 
% ======== EEG Automated preprocessing pipeline %==========%

%% Extract EEG (9 ch), EOG (2 ch), and Trigger
EEG_data = wibcidata.channelData(:, [6 7 8 10 11 12 14 15 16]);   % EEG
EOG_data = wibcidata.channelData(:, [5 9]);                       % EOG
TrigChan = wibcidata.channelData(:, 23);                          % Trigger

EEG = filterStream(EEG_data, 250, 2, 1, 0.05, 1);
% EOG = filterStream(EOG_data, 250, 2, 5, 0.05, 1);

%% TESTER
eog = EOG_data;

%% PCA

% Perform PCA on the EOG data
[coeff, score, latent] = pca(eog); 

% Project the original data onto the principal components
eog_pca = score(:, 1:2);  % Keep the first two principal components

%%
B = (eog_pca' * eog_pca) \ (eog_pca' * EEG);

EEG_corrected = EEG - eog_pca * B;

selectedChannels = EEG_corrected * [-1/16 -1/16 -1/16 -1/8 1 -1/8 -2/8 -2/8 -2/8]';

% selectedChannels = EEG * [-1/8 -1/8 -1/8 -1/8 1 -1/8 -1/8 -1/8 -1/8]';

FilterData = selectedChannels;

[path, name, ~] = fileparts(fullfile(pathname, filename));
save(fullfile(path, [name 'Step2.mat']), 'FilterData', 'eog_pca', 'Trigger', 'all_onsets');
