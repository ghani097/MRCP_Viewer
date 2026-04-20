% File: MRCP_Christine_Study.m
function MRCP_Christine_Study
% MRCP viewer for Christine's study (no EMG, no EOG).
%
% Loads WiBCI CSV files directly, detects triggers from channel 23,
% bandpass-filters all EEG channels, applies a Cz-centred small Laplacian
% over F3,Fz,F4,C3,Cz,C4,P3,Pz,P4, epochs around trigger events, and
% displays the Cz Laplacian MRCP in an interactive single-axis reviewer.
%
% Requires lib/loadWiBCIData_UG.m and lib/filterStream.m on the MATLAB
% path (run setup.m first, or add the lib folder manually).

    % ---------- Defaults ----------
    S = struct();
    S.folderPath = '';
    S.pending = string.empty(0,1);
    S.done    = string.empty(0,1);
    S.fs    = 250;
    S.preS  = 3 * 250;
    S.postS = 3 * 250;
    S.domain     = "TIME";
    S.showAvg    = false;
    S.includeAvg = true;

    % Current-file state
    S.curFile      = "";
    S.epochs1      = [];   % [T x 1 x E]  Cz Laplacian MRCP
    S.excluded     = [];
    S.epochIdx     = 1;
    S.abscissaTime = [];
    S.xShift       = 3;
    S.viewWin      = [-3 3];
    S.summaryCsv   = "MRCP_Christine_Summary.csv";
    S.summaryXlsx  = "MRCP_Christine_Summary.xlsx";

    % ---------- Figure & UI ----------
    H.F = figure('Name','MRCP Christine Study Viewer','NumberTitle','off',...
                 'MenuBar','none','ToolBar','none','Color','w',...
                 'Units','pixels','Position',[100 100 1200 700]);

    H.pnlLeft = uipanel(H.F,'Title','CSV Files','FontWeight','bold',...
                        'Units','pixels','Position',[10 10 370 680]);

    H.pnlRight = uipanel(H.F,'Title','Epoch Viewer','FontWeight','bold',...
                         'Units','pixels','Position',[390 10 800 680]);

    % ----- Left panel -----
    uicontrol(H.pnlLeft,'Style','pushbutton','String','Load CSV Folder...',...
        'Units','pixels','Position',[10 630 350 30],...
        'Callback',@(h,~)onLoadFolder());

    uicontrol(H.pnlLeft,'Style','text','String','Pending Files',...
        'Units','pixels','Position',[10 605 170 20],'BackgroundColor','w',...
        'HorizontalAlignment','left','FontWeight','bold');

    uicontrol(H.pnlLeft,'Style','text','String','Done Files',...
        'Units','pixels','Position',[190 605 170 20],'BackgroundColor','w',...
        'HorizontalAlignment','left','FontWeight','bold');

    H.lbPending = uicontrol(H.pnlLeft,'Style','listbox',...
        'Units','pixels','Position',[10 325 170 280],...
        'Max',1,'Min',0,'Callback',[]);
    H.lbDone = uicontrol(H.pnlLeft,'Style','listbox',...
        'Units','pixels','Position',[190 325 170 280],...
        'Max',1,'Min',0,'Enable','inactive');

    uicontrol(H.pnlLeft,'Style','pushbutton','String','Load Selected File',...
        'Units','pixels','Position',[10 285 350 30],...
        'Callback',@(h,~)onLoadSelected());

    H.txtStatus = uicontrol(H.pnlLeft,'Style','text','String','Status: Ready',...
        'Units','pixels','Position',[10 255 350 20],'BackgroundColor','w',...
        'HorizontalAlignment','left');

    uicontrol(H.pnlLeft,'Style','pushbutton','String','Mark Complete & Save',...
        'Units','pixels','Position',[10 160 350 30],...
        'Callback',@(h,~)onMarkComplete());

    % ----- Right panel: single axis fills the panel -----
    H.axMain = axes('Parent',H.pnlRight,'Units','pixels','Position',[60 90 680 550]);
    title(H.axMain,'Cz Laplacian MRCP');
    xlabel(H.axMain,'Time (s)'); ylabel(H.axMain,'Amplitude (\muV)');

    uicontrol(H.pnlRight,'Style','text','String','Time window [s]:',...
        'Units','pixels','Position',[400 60 120 20],...
        'BackgroundColor','w','HorizontalAlignment','left');

    H.edtWin = uicontrol(H.pnlRight,'Style','edit','String','-3 3',...
        'Units','pixels','Position',[520 60 120 25],...
        'Callback',@(h,~)onTimeWindowChanged());

    H.btnPrev = uicontrol(H.pnlRight,'Style','pushbutton','String','Previous',...
        'Units','pixels','Position',[60 20 100 30],...
        'Callback',@(h,~)nav(-1),'Enable','off');

    H.btnNext = uicontrol(H.pnlRight,'Style','pushbutton','String','Next',...
        'Units','pixels','Position',[170 20 100 30],...
        'Callback',@(h,~)nav(+1),'Enable','off');

    H.btnSpec = uicontrol(H.pnlRight,'Style','pushbutton','String','Spectrum',...
        'Units','pixels','Position',[280 20 100 30],...
        'Callback',@(h,~)toggleDomain(),'Enable','off');

    H.ckExclude = uicontrol(H.pnlRight,'Style','checkbox','String','Exclude Epoch',...
        'Units','pixels','Position',[400 20 130 20],...
        'Callback',@(h,~)toggleExclude(),'Enable','off');

    H.btnAvg = uicontrol(H.pnlRight,'Style','togglebutton','String','Show Average',...
        'Units','pixels','Position',[540 20 120 30],...
        'Callback',@(h,~)toggleAverage(),'Enable','off');

    H.txtEpochInfo = uicontrol(H.pnlRight,'Style','text','String','Epoch: -/-',...
        'Units','pixels','Position',[670 25 110 20],'BackgroundColor','w',...
        'HorizontalAlignment','right');

    guidata(H.F, pack(S, H));
    drawnow;

    % ==========================================================
    % Callbacks
    % ==========================================================

    function onLoadFolder()
        P = uigetdir(pwd, 'Select folder with CSV files');
        if isequal(P, 0), return; end
        D = dir(fullfile(P, '*.csv'));
        if isempty(D)
            set(H.txtStatus, 'String', 'Status: No CSV files found.');
            return;
        end
        S = getS(); Hh = getH();
        S.folderPath = P;
        S.pending = string({D.name}).';
        S.done    = string.empty(0,1);
        [S, Hh] = clearCurrent(S, Hh);
        refreshLists(S, Hh);
        set(Hh.txtStatus, 'String', sprintf('Status: Loaded folder (%d CSV files). Select a file to load.', numel(S.pending)));
        guidata(H.F, pack(S, Hh));
    end

    function onLoadSelected()
        S = getS(); Hh = getH();
        if isempty(S.folderPath) || isempty(S.pending)
            set(Hh.txtStatus, 'String', 'Status: Load a folder first.'); return;
        end
        idx = get(Hh.lbPending, 'Value');
        if isempty(idx) || idx < 1 || idx > numel(S.pending)
            set(Hh.txtStatus, 'String', 'Status: Select a pending file.'); return;
        end
        fname = S.pending(idx);
        fpath = fullfile(S.folderPath, fname);
        try
            [S, Hh] = promptTimeWindow(S, Hh);
            set(Hh.txtStatus, 'String', 'Status: Processing...'); drawnow;
            [S, msg] = loadAndProcess(S, fpath);
            if ~isempty(msg)
                set(Hh.txtStatus, 'String', ['Status: ' msg]);
                enableEpochUI(Hh, false);
            else
                set(Hh.txtStatus, 'String', sprintf('Status: Loaded %s  |  %d epochs  (%d auto-excluded >100µV)', fname, size(S.epochs1, 3), sum(S.excluded)));
                enableEpochUI(Hh, true);
                renderEpoch(S, Hh);
            end
        catch ME
            enableEpochUI(Hh, false);
            [S, Hh] = clearCurrent(S, Hh);
            set(Hh.txtStatus, 'String', sprintf('Status: Error — %s', ME.message));
        end
        guidata(H.F, pack(S, Hh));
    end

    function nav(step)
        S = getS(); Hh = getH();
        if isempty(S.epochs1), return; end
        nE   = size(S.epochs1, 3);
        nTot = nE + 1;   % last slot is the virtual average epoch
        S.epochIdx = min(max(S.epochIdx + step, 1), nTot);
        if S.epochIdx <= nE
            set(Hh.ckExclude, 'Value', S.excluded(S.epochIdx));
        else
            set(Hh.ckExclude, 'Value', ~S.includeAvg);
        end
        renderEpoch(S, Hh);
        guidata(H.F, pack(S, Hh));
    end

    function toggleDomain()
        S = getS(); Hh = getH();
        if S.domain == "TIME"
            S.domain = "FREQ"; set(Hh.btnSpec, 'String', 'Signal');
        else
            S.domain = "TIME"; set(Hh.btnSpec, 'String', 'Spectrum');
        end
        renderEpoch(S, Hh);
        guidata(H.F, pack(S, Hh));
    end

    function toggleExclude()
        S = getS(); Hh = getH();
        if isempty(S.epochs1), return; end
        nE = size(S.epochs1, 3);
        if S.epochIdx <= nE
            S.excluded(S.epochIdx) = logical(get(Hh.ckExclude, 'Value'));
        else
            S.includeAvg = ~logical(get(Hh.ckExclude, 'Value'));
        end
        renderEpoch(S, Hh);
        guidata(H.F, pack(S, Hh));
    end

    function toggleAverage()
        S = getS(); Hh = getH();
        S.showAvg = logical(get(Hh.btnAvg, 'Value'));
        renderEpoch(S, Hh);
        guidata(H.F, pack(S, Hh));
    end

    function onTimeWindowChanged()
        S = getS(); Hh = getH();
        txt  = get(Hh.edtWin, 'String');
        vals = str2num(txt); %#ok<ST2NM>
        if numel(vals) == 2 && vals(1) < vals(2)
            S.viewWin = vals(:).';
            set(Hh.txtStatus, 'String', sprintf('Status: Time window set to [%.3g %.3g] s.', S.viewWin));
        else
            S.viewWin = [-S.xShift S.xShift];
            set(Hh.edtWin, 'String', sprintf('%.0f %.0f', -S.xShift, S.xShift));
            set(Hh.txtStatus, 'String', 'Status: Invalid time window, reverted to default.');
        end
        renderEpoch(S, Hh);
        guidata(H.F, pack(S, Hh));
    end

    function [S, Hh] = promptTimeWindow(S, Hh)
        defaultStr = sprintf('%.0f %.0f', -S.xShift, S.xShift);
        answer = inputdlg('Enter epoch time window [s] as "tmin tmax"  (e.g. -3 3):', ...
                          'Time Window', 1, {defaultStr});
        if isempty(answer)
            S.viewWin = [-S.xShift S.xShift];
        else
            txt  = strtrim(answer{1});
            vals = str2num(txt); %#ok<ST2NM>
            if numel(vals) == 2 && vals(1) < vals(2)
                S.viewWin = vals(:).';
            else
                S.viewWin = [-S.xShift S.xShift];
                set(Hh.txtStatus, 'String', 'Status: Invalid time window, using default.');
            end
        end
        if isfield(Hh, 'edtWin') && ishghandle(Hh.edtWin)
            set(Hh.edtWin, 'String', sprintf('%.3g %.3g', S.viewWin));
        end
    end

    function onMarkComplete()
        S = getS(); Hh = getH();
        if isempty(S.curFile) || isempty(S.epochs1)
            set(Hh.txtStatus, 'String', 'Status: Nothing to save.'); return;
        end
        try
            includedIdx = find(~S.excluded);
            excludedIdx = find(S.excluded);
            [t_ms, t_sec, grandAvg] = computeAveragesForSave(S);

            [~, base, ~] = fileparts(char(S.curFile));
            reviewMat    = string(base) + "_review.mat";
            avgMat       = string(base) + "_averageMRCP.mat";
            outPathReview = fullfile(S.folderPath, reviewMat);
            outPathAvg    = fullfile(S.folderPath, avgMat);

            % Compute peak amplitude & latency of grand average MRCP
            % (MRCP is a negative potential, so peak = minimum)
            if any(~isnan(grandAvg))
                [peakAmp_uV, peakIdx] = min(grandAvg);
                peakLatency_ms = t_ms(peakIdx);
            else
                peakAmp_uV     = NaN;
                peakLatency_ms = NaN;
            end

            % Review MAT — full epoch-level detail for re-analysis
            out = struct();
            out.type           = 0;   % trigger-based (no EMG onsets)
            out.excluded       = S.excluded(:);
            out.includedIdx    = includedIdx(:);
            out.excludedIdx    = excludedIdx(:);
            out.avgIncluded    = double(S.includeAvg);
            out.fs             = S.fs;
            out.preS           = S.preS;
            out.postS          = S.postS;
            out.tmin_s         = S.viewWin(1);
            out.tmax_s         = S.viewWin(2);
            out.t_sec          = t_sec;
            out.t_ms           = t_ms;
            out.grandAvg       = grandAvg;
            out.peakAmp_uV     = peakAmp_uV;
            out.peakLatency_ms = peakLatency_ms;
            out.epochs         = S.epochs1;   % all individual epochs [T x 1 x E]
            save(outPathReview, '-struct', 'out');

            % Average MRCP MAT — self-contained for plotting/group analysis
            nE   = size(S.epochs1, 3);
            nInc = numel(includedIdx);
            nExc = numel(excludedIdx);
            averageMRCP = struct( ...
                'grandAvg',       grandAvg,          ... % [T x 1] Cz Laplacian average
                't_sec',          t_sec,             ...
                't_ms',           t_ms,              ...
                'fs',             S.fs,              ...
                'tmin_s',         S.viewWin(1),      ...
                'tmax_s',         S.viewWin(2),      ...
                'nEpochs',        nE,                ...
                'nIncluded',      nInc,              ...
                'nExcluded',      nExc,              ...
                'includedIdx',    includedIdx(:),    ...
                'excludedIdx',    excludedIdx(:),    ...
                'peakAmp_uV',     peakAmp_uV,        ...
                'peakLatency_ms', peakLatency_ms,    ...
                'sourceFile',     string(S.curFile));
            save(outPathAvg, '-struct', 'averageMRCP');

            % Folder summary Excel (and CSV backup)
            row  = table( ...
                string(base),                      ...
                nE,                                ...
                nInc,                              ...
                nExc,                              ...
                S.viewWin(1),                      ...
                S.viewWin(2),                      ...
                S.fs,                              ...
                double(S.includeAvg),              ...
                peakAmp_uV,                        ...
                peakLatency_ms,                    ...
                string(list2str(includedIdx)),     ...
                string(list2str(excludedIdx)),     ...
                string(avgMat),                    ...
                'VariableNames', { ...
                    'filename',       ...
                    'nEpochs',        ...
                    'nIncluded',      ...
                    'nExcluded',      ...
                    'tmin_s',         ...
                    'tmax_s',         ...
                    'fs_Hz',          ...
                    'avgIncluded',    ...
                    'peakAmp_uV',     ...
                    'peakLatency_ms', ...
                    'includedIdx',    ...
                    'excludedIdx',    ...
                    'averageMRCP_mat'});
            csvPath  = fullfile(S.folderPath, S.summaryCsv);
            xlsxPath = fullfile(S.folderPath, S.summaryXlsx);
            if exist(csvPath, 'file')
                try, T = readtable(csvPath); T = [T; row]; catch, T = row; end %#ok<AGROW>
            else
                T = row;
            end
            try, writetable(T, csvPath);  catch, end
            try, writetable(T, xlsxPath); catch, end

            % Move to Done list
            sel = get(Hh.lbPending, 'Value');
            S.done(end+1,1) = S.pending(sel);
            S.pending(sel)  = [];
            sel = min(max(sel, 1), max(1, numel(S.pending)));
            set(Hh.lbPending, 'Value', sel);
            [S, Hh] = clearCurrent(S, Hh);
            refreshLists(S, Hh);
            enableEpochUI(Hh, false);
            set(Hh.txtStatus, 'String', sprintf('Saved: %s  |  Peak: %.2f µV @ %.0f ms', avgMat, peakAmp_uV, peakLatency_ms));
        catch ME
            set(Hh.txtStatus, 'String', sprintf('Status: Save error — %s', ME.message));
        end
        guidata(H.F, pack(S, Hh));
    end

    % ==========================================================
    % Rendering
    % ==========================================================

    function renderEpoch(S, Hh)
        if isempty(S.epochs1)
            cla(Hh.axMain);
            set(Hh.txtEpochInfo, 'String', 'Epoch: -/-');
            return;
        end
        E    = S.epochIdx;
        nE   = size(S.epochs1, 3);
        nTot = nE + 1;
        isAvgView = (E == nTot);

        if S.domain == "TIME"
            x = S.abscissaTime;
            if ~isAvgView
                y = squeeze(S.epochs1(:,:,E));
            else
                y = squeeze(mean(S.epochs1, 3));
            end
            xlab = 'Time (s)';
        else
            if ~isAvgView
                [y, x] = computePSD(squeeze(S.epochs1(:,:,E)), S.fs);
            else
                [y, x] = avgPSD(S.epochs1, S.fs);
            end
            xlab = 'Frequency (Hz)';
        end

        cla(Hh.axMain); axes(Hh.axMain); %#ok<LAXES>
        hold(Hh.axMain, 'on');
        if isAvgView
            % Average-view slot: draw the grand average as red bold line
            plot(x, y, 'r', 'LineWidth', 2.5);
        else
            plot(x, y);
        end
        if S.domain == "TIME"
            xlim(S.viewWin);
            xline(0, 'r--', 'LineWidth', 1.0);
        end
        if ~isAvgView
            title(sprintf('Cz Laplacian MRCP — Epoch %d / %d', E, nTot));
        else
            title('Cz Laplacian MRCP — Average (included epochs)');
        end
        ylabel('Amplitude (\muV)'); xlabel(xlab);

        if S.showAvg && ~isAvgView
            inc = ~S.excluded;
            if S.domain == "TIME"
                gAvg = squeeze(mean(S.epochs1(:,:,inc), 3));
                plot(S.abscissaTime, gAvg, 'r', 'LineWidth', 2.5);
                legend({'Epoch','Average'}, 'Location', 'best');
            else
                [pAvg, fAvg] = avgPSD(S.epochs1(:,:,inc), S.fs);
                plot(fAvg, pAvg, 'r', 'LineWidth', 2.5);
                legend({'Epoch','Avg PSD'}, 'Location', 'best');
            end
        else
            legend('off');
        end
        hold(Hh.axMain, 'off');

        % UI state
        set(Hh.txtEpochInfo, 'String', sprintf('Epoch: %d/%d', E, nTot));
        set(Hh.btnPrev, 'Enable', onoff(E > 1));
        set(Hh.btnNext, 'Enable', onoff(E < nTot));
        if ~isAvgView
            set(Hh.ckExclude, 'Value', S.excluded(E));
        else
            set(Hh.ckExclude, 'Value', ~S.includeAvg);
        end
    end

    % ==========================================================
    % EEG processing pipeline
    % ==========================================================

    function [S, msg] = loadAndProcess(S, csvFullPath)
        msg = '';

        % 1) Load CSV
        wibcidata = loadWiBCIData_UG(csvFullPath, 1);

        S.fs      = 250;
        S.curFile = string(csvFullPath);

        % 2) Validate time window
        if isempty(S.viewWin) || numel(S.viewWin) ~= 2
            S.viewWin = [-S.xShift S.xShift];
        end
        tmin = S.viewWin(1);
        tmax = S.viewWin(2);
        if ~(tmin < 0 && tmax > 0)
            msg = 'Invalid time window — tmin must be < 0 and tmax > 0.';
            return;
        end
        S.preS   = round(-tmin * S.fs);
        S.postS  = round( tmax * S.fs);
        S.xShift = -tmin;

        % 3) Extract all EEG channels and trigger
        %    Christine's study: all 16 data channels are EEG (no EOG, no EMG)
        EEG_data = wibcidata.channelData(:, 4:19);   % all 16 EEG channels
        TrigChan = wibcidata.channelData(:, 23);      % Trigger

        % 4) Bandpass filter all EEG channels (0.05–1 Hz, order 2, zero-phase)
        EEG = filterStream(EEG_data, S.fs, 2, 1, 0.05, 1);

        % 5) Select F3,Fz,F4,C3,Cz,C4,P3,Pz,P4 by channel name for Laplacian
        lapOrder = {'F3','Fz','F4','C3','Cz','C4','P3','Pz','P4'};
        lapCols  = findChannels(wibcidata.channelNames, lapOrder) - 3;  % EEG_data col = channelData col - 3
        EEG_lap  = EEG(:, lapCols);

        % 6) Cz-centred small Laplacian → single channel
        %    Channel order: [F3 Fz F4 C3 Cz C4 P3 Pz P4], Cz is index 5
        lapWeights = [-1/8 -1/8 -1/8 -1/8 1 -1/8 -1/8 -1/8 -1/8];
        FilterData = EEG_lap * lapWeights';

        % 7) Detect trigger rising edges (channel 23)
        max_trig = max(TrigChan);
        if max_trig == 0
            msg = 'Trigger channel is all zeros — no events found.';
            return;
        end
        trig_norm   = TrigChan / max_trig;
        trig_binary = trig_norm > 0.5;
        trig_diff   = diff(trig_binary);
        events      = find(trig_diff == 1) + 1;   % rising edges

        if isempty(events)
            msg = 'No trigger events detected. Check trigger channel (col 23).';
            return;
        end

        % 8) Epoch Cz Laplacian around triggers
        E1 = epochData(FilterData, events, S.preS, S.postS);

        if isempty(E1)
            msg = sprintf('Epoching failed — no events fit within data bounds (preS=%d, postS=%d).', S.preS, S.postS);
            return;
        end

        % 9) Per-epoch cleaning
        % a) Linear detrend — removes residual slow linear drift within each epoch
        for e = 1:size(E1, 3)
            E1(:,:,e) = detrend(E1(:,:,e));
        end

        % b) Baseline correction — subtract mean of the full pre-trigger window
        %    (samples 1:preS, from epoch start up to t=0)
        %    This is critical for MRCP amplitude interpretation.
        baselineIdx = 1:S.preS;
        for e = 1:size(E1, 3)
            E1(:,:,e) = E1(:,:,e) - mean(E1(baselineIdx,:,e));
        end

        % c) Amplitude threshold rejection — auto-flag noisy epochs
        %    Epochs whose peak absolute amplitude exceeds the threshold are
        %    pre-marked as excluded; you can still toggle them in the GUI.
        ampThreshold = 100;   % µV — adjust if needed
        autoExcluded = false(size(E1, 3), 1);
        for e = 1:size(E1, 3)
            if max(abs(E1(:,:,e))) > ampThreshold
                autoExcluded(e) = true;
            end
        end

        S.epochs1    = E1;
        S.excluded   = autoExcluded;
        S.includeAvg = true;
        S.epochIdx   = 1;
        t = (1:size(E1,1)) ./ S.fs;
        S.abscissaTime = t - S.xShift;   % seconds; 0 = trigger
    end

    % ==========================================================
    % Utilities
    % ==========================================================

    function [psdMean, f] = avgPSD(epochs, fs)
        nEp = size(epochs, 3);
        acc = [];
        for k = 1:nEp
            [P, f] = computePSD(squeeze(epochs(:,:,k)), fs);
            if k == 1, acc = zeros(size(P)); end
            acc = acc + P;
        end
        psdMean = acc / nEp;
    end

    function [t_ms, t_sec, grandAvg] = computeAveragesForSave(S)
        inc = ~S.excluded;
        if ~any(inc)
            grandAvg = nan(size(S.epochs1,1), 1);
        else
            grandAvg = squeeze(mean(S.epochs1(:,:,inc), 3));
        end
        t_sec = S.abscissaTime(:);
        t_ms  = 1000 * t_sec;
    end

    function [S, Hh] = clearCurrent(S, Hh)
        S.curFile = ""; S.epochs1 = [];
        S.excluded = []; S.epochIdx = 1; S.domain = "TIME";
        S.showAvg = false; S.includeAvg = true;
        S.xShift = 3; S.viewWin = [-3 3];
        cla(Hh.axMain);
        set(Hh.txtEpochInfo, 'String', 'Epoch: -/-');
        set(Hh.btnSpec, 'String', 'Spectrum');
        if isfield(Hh,'edtWin') && ishghandle(Hh.edtWin)
            set(Hh.edtWin, 'String', '-3 3');
        end
    end

    function refreshLists(S, Hh)
        set(Hh.lbPending, 'String', cellstr(S.pending));
        set(Hh.lbDone,    'String', cellstr(S.done));
        if ~isempty(S.pending), set(Hh.lbPending, 'Value', 1); end
    end

    function enableEpochUI(Hh, tf)
        en = onoff(tf);
        set(Hh.btnPrev,  'Enable', en);
        set(Hh.btnNext,  'Enable', en);
        set(Hh.btnSpec,  'Enable', en);
        set(Hh.ckExclude,'Enable', en);
        set(Hh.btnAvg,   'Enable', en);
    end

    function s = onoff(tf)
        if tf, s = 'on'; else, s = 'off'; end
    end

    function S = getS()
        P = guidata(H.F); S = P.S;
    end

    function Hh = getH()
        P = guidata(H.F); Hh = P.H;
    end

    function P = pack(S, Hh)
        P = struct('S', S, 'H', Hh);
    end

    function s = list2str(vec)
        if isempty(vec), s = ""; return; end
        s = sprintf('%d,', vec(:));
        s = string(s(1:end-1));
    end

end % END MRCP_Christine_Study


% ======================================================================
% File-scoped helpers
% ======================================================================

function E = epochData(data, onsets, preS, postS)
% Epoch data around event indices.
%   data   : [samples x channels]
%   onsets : vector of sample indices
%   returns: [T x C x nEpochs]
    if isempty(data) || isempty(onsets), E = []; return; end
    if isvector(data), data = data(:); end
    [N, C] = size(data);
    T    = preS + postS + 1;
    keep = onsets(onsets - preS >= 1 & onsets + postS <= N);
    nE   = numel(keep);
    if nE == 0, E = []; return; end
    E = zeros(T, C, nE);
    for i = 1:nE
        idx = (keep(i) - preS):(keep(i) + postS);
        E(:,:,i) = data(idx, :);
    end
end

function idx = findChannels(channelNames, labels)
% Return channelData column indices for each label (case-insensitive match).
    namesLower = lower(strtrim(channelNames));
    idx = zeros(1, numel(labels));
    for i = 1:numel(labels)
        match = find(strcmp(namesLower, lower(strtrim(labels{i}))));
        if isempty(match)
            error('MRCP_Christine_Study:chanNotFound', ...
                  'Channel "%s" not found.\nAvailable channels: %s', ...
                  labels{i}, strjoin(channelNames, ', '));
        end
        idx(i) = match(1);
    end
end

function [Y, X] = computePSD(epochMat, fs)
% Single-sided periodogram.  epochMat: [T x C],  Y: [F x C],  X: [F x 1]
    if isvector(epochMat), epochMat = epochMat(:); end
    [T, C] = size(epochMat);
    nfft   = 2^nextpow2(T);
    f      = (0:nfft-1) * (fs / nfft);
    half   = 1:floor(nfft / 2);
    Y = zeros(numel(half), C);
    for c = 1:C
        x    = epochMat(:,c);
        Xfft = fft(x - mean(x), nfft);
        P    = abs(Xfft / nfft).^2;
        Y(:,c) = P(half).';
    end
    X = f(half).';
end
