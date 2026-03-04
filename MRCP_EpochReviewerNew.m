% File: gui/MRCP_EpochReviewer.m
function MRCP_EpochReviewerNew
% Figure-based GUI for reviewing epochs across .mat files in a folder.
% Adds "Type (1=Onsets)" checkbox: 1→use onsets, 0→use triggers.
% Locks type after the first file is loaded; re-enable on new folder.
% New: Adds a virtual "Average" epoch at the end (n+1) showing the
% average of all epochs (display only). Users can include/exclude this
% Average epoch via the same "Exclude Epoch" checkbox while viewing it.
% Also records whether the Average MRCP is included in the folder summary.

    % ---------- Defaults ----------
    S = struct();
    S.folderPath = '';
    S.pending = string.empty(0,1);
    S.done = string.empty(0,1);
    S.fs = 250;                  % default if not present in file
    S.preS  = 3 * S.fs;          % samples before event (will be overwritten from window)
    S.postS = 3 * S.fs;          % samples after event  (will be overwritten from window)
    S.domain = "TIME";           % or "FREQ"
    S.showAvg = false;
    S.useOnsets = false;         % type: 0=triggers, 1=onsets
    S.includeAvg = true;         % include the average epoch by default

    % Current-file state
    S.curFile = "";
    S.epochs1 = [];              % [T x C x E]
    S.epochs2 = [];              % [T x C2 x E]
    S.excluded = [];
    S.epochIdx = 1;
    S.abscissaTime = [];         % time axis (s), centered with -xShift
    S.xShift = 3;                % seconds (used for default window)
    S.viewWin = [-S.xShift S.xShift];  % display time window [s]
    S.summaryCsv = "MRCP_Review_Summary.csv";
    S.summaryXlsx = "MRCP_Review_Summary.xlsx";

    % ---------- Figure & UI ----------
    H.F = figure('Name','MRCP Epoch Reviewer','NumberTitle','off',...
                 'MenuBar','none','ToolBar','none','Color','w',...
                 'Units','pixels','Position',[100 100 1200 700]);

    % Panels
    H.pnlLeft = uipanel(H.F,'Title','Files','FontWeight','bold',...
                        'Units','pixels','Position',[10 10 370 680]);

    H.pnlRight = uipanel(H.F,'Title','Epoch Viewer','FontWeight','bold',...
                         'Units','pixels','Position',[390 10 800 680]);

    % Left panel controls
    uicontrol(H.pnlLeft,'Style','pushbutton','String','Load Folder...',...
        'Units','pixels','Position',[10 630 350 30],...
        'Callback',@(h,~)onLoadFolder());

    % ---- Type selector (select once) ----
    H.ckType = uicontrol(H.pnlLeft,'Style','checkbox','String','Type = 1 (Use Onsets)',...
        'Units','pixels','Position',[10 605 105 20],...
        'Value',0,'Callback',@(h,~)onTypeChanged());

    uicontrol(H.pnlLeft,'Style','text','String','Pending Files',...
        'Units','pixels','Position',[10 585 170 20],'BackgroundColor','w',...
        'HorizontalAlignment','left','FontWeight','bold');

    uicontrol(H.pnlLeft,'Style','text','String','Done Files',...
        'Units','pixels','Position',[190 585 170 20],'BackgroundColor','w',...
        'HorizontalAlignment','left','FontWeight','bold');

    H.lbPending = uicontrol(H.pnlLeft,'Style','listbox',...
        'Units','pixels','Position',[10 305 170 280],...
        'Max',1,'Min',0,'Callback',[]);
    H.lbDone = uicontrol(H.pnlLeft,'Style','listbox',...
        'Units','pixels','Position',[190 305 170 280],...
        'Max',1,'Min',0,'Enable','inactive');

    uicontrol(H.pnlLeft,'Style','pushbutton','String','Load Selected File',...
        'Units','pixels','Position',[10 265 350 30],...
        'Callback',@(h,~)onLoadSelected());

    H.txtStatus = uicontrol(H.pnlLeft,'Style','text','String','Status: Ready',...
        'Units','pixels','Position',[10 235 350 20],'BackgroundColor','w',...
        'HorizontalAlignment','left');

    uicontrol(H.pnlLeft,'Style','pushbutton','String','Mark Complete & Save',...
        'Units','pixels','Position',[10 140 350 30],...
        'Callback',@(h,~)onMarkComplete());

    % Right panel controls & axes
    H.axTop = axes('Parent',H.pnlRight,'Units','pixels','Position',[60 380 680 250]);
    title(H.axTop,'Reference Epoch'); ylabel(H.axTop,'Amplitude');

    H.axBot = axes('Parent',H.pnlRight,'Units','pixels','Position',[60 90 680 250]);
    title(H.axBot,'Main Epoch'); xlabel(H.axBot,'Time (s)'); ylabel(H.axBot,'Amplitude');

    % --- Time window controls (display only) ---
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

    guidata(H.F,pack(S,H));
    drawnow;

    % ---------- Callbacks ----------
    function onTypeChanged()
        S = getS(); Hh = getH();
        S.useOnsets = logical(get(Hh.ckType,'Value'));
        set(Hh.txtStatus,'String',sprintf('Status: Type=%d (%s).',...
            S.useOnsets, tern(S.useOnsets,'Onsets','Triggers')));
        guidata(H.F,pack(S,Hh));
    end

    function onLoadFolder()
        P = uigetdir(pwd,'Select folder with .mat files');
        if isequal(P,0), return; end
        D = dir(fullfile(P,'*.mat'));
        if isempty(D)
            set(H.txtStatus,'String','Status: No .mat files found.');
            return;
        end
        S = getS(); Hh = getH();
        S.folderPath = P;
        S.pending = string({D.name}).';
        S.done = string.empty(0,1);
        [S, Hh] = clearCurrent(S, Hh);
        refreshLists(S, Hh);
        % Re-enable type selection on new folder
        set(Hh.ckType,'Enable','on');
        set(Hh.txtStatus,'String',sprintf('Status: Loaded folder (%d files). Select Type then load a file.',numel(S.pending)));
        guidata(H.F,pack(S,Hh));
    end

    function onLoadSelected()
        S = getS(); Hh = getH();
        if isempty(S.folderPath) || isempty(S.pending)
            set(Hh.txtStatus,'String','Status: Select a folder and a pending file.'); return;
        end
        idx = get(Hh.lbPending,'Value');
        if isempty(idx) || idx<1 || idx>numel(S.pending)
            set(Hh.txtStatus,'String','Status: Select a pending file.'); return;
        end
        fname = S.pending(idx);
        fpath = fullfile(S.folderPath, fname);
        try
            % --- 1) Ask for time window (in seconds) BEFORE epoching ---
            [S, Hh] = promptTimeWindow(S, Hh);   % sets S.viewWin

            % --- 2) Load and epoch using that window ---
            [S, msg] = loadAndPrepare(S, fpath);
            if ~isempty(msg)
                set(Hh.txtStatus,'String',['Status: ' msg]);
            else
                set(Hh.txtStatus,'String',sprintf('Status: Loaded %s', fname));
            end
            enableEpochUI(Hh,true);
            % Lock type after first load
            set(Hh.ckType,'Enable','off');
            renderEpoch(S, Hh);
        catch ME
            enableEpochUI(Hh,false);
            [S, Hh] = clearCurrent(S, Hh);
            set(Hh.txtStatus,'String',sprintf('Status: Error loading file: %s', ME.message));
        end
        guidata(H.F,pack(S,Hh));
    end

    function nav(step)
        S = getS(); Hh = getH();
        if isempty(S.epochs1), return; end
        nE = size(S.epochs1,3);
        nTot = nE + 1; % virtual average epoch at the end
        S.epochIdx = min(max(S.epochIdx + step, 1), nTot);
        if S.epochIdx<=nE
            set(Hh.ckExclude,'Value', S.excluded(S.epochIdx));
        else
            set(Hh.ckExclude,'Value', ~S.includeAvg); % exclude flag for average
        end
        renderEpoch(S, Hh);
        guidata(H.F,pack(S,Hh));
    end

    function toggleDomain()
        S = getS(); Hh = getH();
        if S.domain=="TIME"
            S.domain="FREQ"; set(Hh.btnSpec,'String','Signal');
        else
            S.domain="TIME"; set(Hh.btnSpec,'String','Spectrum');
        end
        renderEpoch(S, Hh);
        guidata(H.F,pack(S,Hh));
    end

    function toggleExclude()
        S = getS(); Hh = getH();
        if isempty(S.epochs1), return; end
        nE = size(S.epochs1,3);
        if S.epochIdx<=nE
            S.excluded(S.epochIdx) = logical(get(Hh.ckExclude,'Value'));
        else
            S.includeAvg = ~logical(get(Hh.ckExclude,'Value')); % toggle average include
        end
        renderEpoch(S, Hh);
        guidata(H.F,pack(S,Hh));
    end

    function toggleAverage()
        S = getS(); Hh = getH();
        S.showAvg = logical(get(Hh.btnAvg,'Value'));
        renderEpoch(S, Hh);
        guidata(H.F,pack(S,Hh));
    end

    % Time-window edit callback (display only; epochs already contain data)
    function onTimeWindowChanged()
        S = getS(); Hh = getH();
        txt = get(Hh.edtWin,'String');
        vals = str2num(txt); %#ok<ST2NM>
        if numel(vals)==2 && vals(1) < vals(2)
            % pure display: use exactly what user typed
            S.viewWin = vals(:).';
            set(Hh.txtStatus,'String', ...
                sprintf('Status: Time window set to [%.3g %.3g] s.', S.viewWin));
        else
            % revert to default based on current xShift
            S.viewWin = [-S.xShift S.xShift];
            set(Hh.edtWin,'String',sprintf('%.0f %.0f',-S.xShift,S.xShift));
            set(Hh.txtStatus,'String', ...
                'Status: Invalid time window, reverted to default.');
        end
        renderEpoch(S,Hh);
        guidata(H.F,pack(S,Hh));
    end

    % Prompt for initial time window (used to set epoch length)
    function [S, Hh] = promptTimeWindow(S, Hh)
        defaultStr = sprintf('%.0f %.0f', -S.xShift, S.xShift);
        answer = inputdlg('Enter time window [s] as "tmin tmax":', ...
                          'Time window', 1, {defaultStr});
        if isempty(answer)
            % cancelled: use default
            S.viewWin = [-S.xShift S.xShift];
        else
            txt = strtrim(answer{1});
            vals = str2num(txt); %#ok<ST2NM>
            if numel(vals)==2 && vals(1) < vals(2)
                S.viewWin = vals(:).';
            else
                S.viewWin = [-S.xShift S.xShift];
                set(Hh.txtStatus,'String','Status: Invalid time window, using default.');
            end
        end

        % show the chosen window in the edit box
        if isfield(Hh,'edtWin') && ishghandle(Hh.edtWin)
            set(Hh.edtWin,'String',sprintf('%.3g %.3g', S.viewWin));
        end
    end

    function onMarkComplete()
        S = getS(); Hh = getH();
        if isempty(S.curFile)
            set(Hh.txtStatus,'String','Status: Nothing to save.'); return;
        end
        try
            % Prepare marks & averages
            includedIdx = find(~S.excluded);
            excludedIdx = find(S.excluded);
            [t_ms, t_sec, gMain, gRef] = computeAveragesForSave(S); % averages over included

            % ---- Save review MAT ----
            [~, base, ~] = fileparts(S.curFile);
            reviewMat = base + "_review.mat";
            outPathReview = fullfile(S.folderPath, reviewMat);
            out = struct();
            out.type = double(S.useOnsets); % 1=onsets, 0=triggers
            out.excluded = S.excluded(:);
            out.includedIdx = includedIdx(:);
            out.excludedIdx = excludedIdx(:);
            out.avgIncluded = double(S.includeAvg); % 1 if average epoch is included
            out.fs = S.fs; out.preS = S.preS; out.postS = S.postS;
            out.t_sec = t_sec; out.t_ms = t_ms;
            out.grandAvgMain = gMain; out.grandAvgRef = gRef;
            save(outPathReview,'-struct','out');

            % ---- Save average-only MAT ----
            avgMat = base + "_averageMRCP.mat";
            outPathAvg = fullfile(S.folderPath, avgMat);
            averageMRCP = struct('type', double(S.useOnsets), ...
                                 't_sec', t_sec, 't_ms', t_ms, ...
                                 'grandAvgMain', gMain, 'grandAvgRef', gRef, ...
                                 'fs', S.fs);
            save(outPathAvg,'-struct','averageMRCP');

            % ---- Append to folder summary CSV/XLSX ----
            nE = size(S.epochs1,3);
            nInc = numel(includedIdx);
            nExc = numel(excludedIdx);
            incStr = list2str(includedIdx);
            excStr = list2str(excludedIdx);
            row = table(string(base), double(S.useOnsets), nE, nInc, nExc, ...
                        string(incStr), string(excStr), double(S.includeAvg), string(avgMat), ...
                        'VariableNames', {'filename','type','nEpochs','nIncluded','nExcluded','includedIdx','excludedIdx','avgIncluded','averageMRCP_mat'});
            csvPath = fullfile(S.folderPath, S.summaryCsv);
            xlsxPath = fullfile(S.folderPath, S.summaryXlsx);
            if exist(csvPath,'file')
                try
                    T = readtable(csvPath);
                    T = [T; row]; %#ok<AGROW>
                catch
                    T = row;
                end
            else
                T = row;
            end
            try, writetable(T, csvPath); catch, end
            try, writetable(T, xlsxPath); catch, end

            % Move file from Pending -> Done, clear current
            sel = get(Hh.lbPending,'Value');
            S.done(end+1,1) = S.pending(sel);
            S.pending(sel) = [];
            sel = min(max(sel,1), max(1,numel(S.pending)));
            set(Hh.lbPending,'Value', sel);
            [S, Hh] = clearCurrent(S, Hh);
            refreshLists(S, Hh);
            enableEpochUI(Hh,false);
            % Keep type locked until folder reload
            set(Hh.txtStatus,'String',sprintf('Saved: %s, %s, summary updated.', reviewMat, avgMat));
        catch ME
            set(Hh.txtStatus,'String',sprintf('Status: Save error: %s',ME.message));
        end
        guidata(H.F,pack(S,Hh));
    end

    % ---------- Rendering ----------
    function renderEpoch(S, Hh)
        if isempty(S.epochs1)
            cla(Hh.axTop); cla(Hh.axBot);
            set(Hh.txtEpochInfo,'String','Epoch: -/-');
            return;
        end
        E = S.epochIdx;
        nE = size(S.epochs1,3);
        nTot = nE + 1; % include virtual average epoch
        isAvgView = (E==nTot);

        % Data selection by domain
        if S.domain=="TIME"
            xTop  = S.abscissaTime;
            xBot  = S.abscissaTime;
            if ~isAvgView
                yTop  = squeeze(S.epochs2(:,:,E));  % T x C2
                yBot  = squeeze(S.epochs1(:,:,E));  % T x C
            else
                % For virtual average (last index), average ALL epochs
                yTop = squeeze(mean(S.epochs2, 3));
                yBot = squeeze(mean(S.epochs1, 3));
            end
            xlab  = 'Time (s)';
        else
            if ~isAvgView
                [yTop,  xTop] = computePSD(squeeze(S.epochs2(:,:,E)), S.fs);
                [yBot,  xBot] = computePSD(squeeze(S.epochs1(:,:,E)), S.fs);
            else
                % In frequency domain, average PSD across ALL epochs
                [yTop,  xTop] = avgPSD(S.epochs2, S.fs);
                [yBot,  xBot] = avgPSD(S.epochs1, S.fs);
            end
            xlab  = 'Frequency (Hz)';
        end

        % --- Top (reference) ---
        cla(Hh.axTop); axes(Hh.axTop); %#ok<LAXES>
        plot(xTop, yTop);
        if ~isAvgView
            title(sprintf('Reference Epoch (Type=%d)', S.useOnsets));
        else
            title('Reference Average (all epochs)');
        end
        ylabel('Amplitude');
        if S.domain=="TIME"
            if ~isempty(S.viewWin)
                xlim(S.viewWin);
            else
                xlim([-S.xShift S.xShift]);
            end
        end

        if S.showAvg && S.domain=="TIME" && ~isAvgView
            inc = ~S.excluded;
            gRef = squeeze(mean(S.epochs2(:,:,inc), 3));
            hold on; plot(S.abscissaTime, gRef, 'LineWidth', 2.0); hold off;
            legend({'Epoch','Average'},'Location','best');
        elseif S.showAvg && S.domain=="FREQ" && ~isAvgView
            inc = ~S.excluded;
            [psdRef, fRef] = avgPSD(S.epochs2(:,:,inc), S.fs);
            hold on; plot(fRef, psdRef, 'LineWidth', 2.0); hold off;
            legend({'Epoch','Avg PSD'},'Location','best');
        else
            legend('off');
        end

        % --- Bottom (main) ---
        cla(Hh.axBot); axes(Hh.axBot); %#ok<LAXES>
        plot(xBot, yBot);
        if ~isAvgView
            title('Main Epoch');
        else
            title('Main Epoch');
        end
        ylabel('Amplitude'); xlabel(xlab);
        if S.domain=="TIME"
            if ~isempty(S.viewWin)
                xlim(S.viewWin);
            else
                xlim([-S.xShift S.xShift]);
            end
        end

        if S.showAvg && S.domain=="TIME" && ~isAvgView
            inc = ~S.excluded;
            gMain = squeeze(mean(S.epochs1(:,:,inc), 3));
            hold on; plot(S.abscissaTime, gMain, 'LineWidth', 2.0); hold off;
            legend({'Epoch','Average'},'Location','best');
        elseif S.showAvg && S.domain=="FREQ" && ~isAvgView
            inc = ~S.excluded;
            [psdMain, fMain] = avgPSD(S.epochs1(:,:,inc), S.fs);
            hold on; plot(fMain, psdMain, 'LineWidth', 2.0); hold off;
            legend({'Epoch','Avg PSD'},'Location','best');
        else
            % keep legend state from top
        end

        % UI state
        set(Hh.txtEpochInfo,'String',sprintf('Epoch: %d/%d%s',E,nTot, tern(isAvgView,'','')));
        set(Hh.btnPrev,'Enable', onoff(E>1));
        set(Hh.btnNext,'Enable', onoff(E<nTot));
        if ~isAvgView
            set(Hh.ckExclude,'Value', S.excluded(E));
        else
            set(Hh.ckExclude,'Value', ~S.includeAvg);
        end
        
    end

    % ---------- Loading & prep ----------
    function [S, msg] = loadAndPrepare(S, fileFullPath)
        msg = '';
        dat = load(fileFullPath);
        S.curFile = string(fileFullPath);

        % fs
        S.fs = safeGet(dat, 'fs', S.fs);

        % Convert chosen time window (S.viewWin) to samples
        if isempty(S.viewWin) || numel(S.viewWin)~=2
            S.viewWin = [-S.xShift S.xShift];
        end
        tmin = S.viewWin(1);
        tmax = S.viewWin(2);

        % Basic validity: must cross time zero
        if ~(tmin < 0 && tmax > 0 && tmin < tmax)
            msg = 'Invalid time window (must satisfy tmin < 0 < tmax).';
            return;
        end

        % samples before/after event
        S.preS  = round(-tmin * S.fs);   % e.g. tmin = -4 -> 4*fs samples before
        S.postS = round( tmax * S.fs);   % e.g. tmax =  4 -> 4*fs samples after
        S.xShift = -tmin;                % so event occurs at time 0

        % Required signals
        FilterData = safeGet(dat,'FilterData',[]);
        Trigger    = safeGet(dat,'Trigger',[]);
        eog_pca    = safeGet(dat,'eog_pca',[]);

        if isempty(FilterData) || isempty(Trigger)
            msg = 'Missing FilterData or Trigger in file.'; return;
        end
        if isempty(eog_pca)
            eog_pca = FilterData(:,1); % fallback
        end
        if isrow(Trigger), Trigger = Trigger(:); end
        if ~islogical(Trigger), Trigger = Trigger~=0; end

        % Event selection based on type
        events = [];
        if S.useOnsets
            events = getOnsetsVector(dat);
            if isempty(events)
                msg = 'Onsets not found/invalid, falling back to Triggers.';
            end
        end
        if isempty(events)
            events = find(Trigger);
        end

        if isempty(events)
            msg = tern(~isempty(msg), msg, 'No events found.'); return;
        end

        % Epoching
        E1 = epochData(FilterData, events, S.preS, S.postS);
        refSig = eog_pca;
        if size(refSig,2)>1, refSig = refSig(:,1); end
        E2 = epochData(refSig, events, S.preS, S.postS);

        if isempty(E1) || isempty(E2)
            msg = 'Epoching failed (empty epochs).'; return;
        end

        S.epochs1 = E1; S.epochs2 = E2;
        S.excluded = false(size(E1,3),1);
        S.includeAvg = true; % reset per file
        S.epochIdx = 1;
        t = (1:size(E1,1))./S.fs;
        S.abscissaTime = t - S.xShift;   % time axis in seconds

        % If for some reason window missing, use full data range
        if isempty(S.viewWin) || numel(S.viewWin)~=2
            S.viewWin = [min(S.abscissaTime) max(S.abscissaTime)];
        end
    end

    % ---------- Utilities ----------
    function v = safeGet(s, field, defaultVal)
        if isstruct(s) && isfield(s, field)
            v = s.(field);
        else
            v = defaultVal;
        end
    end

    function onsets = getOnsetsVector(dat)
        % Try common names; ensure column vector of valid sample indices
        onsets = [];
        cand = {};
        if isstruct(dat)
            if isfield(dat,'all_onsets'), cand{end+1} = dat.all_onsets; end %#ok<AGROW>
            if isfield(dat,'onsets'),     cand{end+1} = dat.onsets;     end %#ok<AGROW>
        end
        for i=1:numel(cand)
            v = cand{i};
            if isempty(v), continue; end
            v = v(:);
            if ~isnumeric(v), continue; end
            v = round(v);
            v = v(~isnan(v) & isfinite(v));
            v = unique(v);
            if ~isempty(v)
                onsets = v;
                return;
            end
        end
    end

    function [psdMean, f] = avgPSD(epochs, fs)
        E = size(epochs,3);
        for k = 1:E
            [P, f] = computePSD(squeeze(epochs(:,:,k)), fs);
            if k==1, acc = zeros(size(P)); end %#ok<AGROW>
            acc = acc + P;
        end
        psdMean = acc / E;
    end

    function [t_ms, t_sec, gMain, gRef] = computeAveragesForSave(S)
        % Save averages across INCLUDED epochs (unchanged logic)
        inc = ~S.excluded;
        if ~any(inc)
            gMain = nan(size(S.epochs1,1), size(S.epochs1,2));
            gRef  = nan(size(S.epochs2,1), size(S.epochs2,2));
        else
            gMain = squeeze(mean(S.epochs1(:,:,inc), 3)); % T x C
            gRef  = squeeze(mean(S.epochs2(:,:,inc), 3)); % T x C2
        end
        t_sec = S.abscissaTime(:);
        t_ms = 1000 * t_sec;
    end

    function [S, Hh] = clearCurrent(S, Hh)
        S.curFile = ""; S.epochs1=[]; S.epochs2=[];
        S.excluded=[]; S.epochIdx=1; S.domain="TIME"; S.showAvg=false; S.includeAvg=true;
        S.xShift = 3;
        S.viewWin = [-S.xShift S.xShift];
        cla(Hh.axTop); cla(Hh.axBot);
        set(Hh.txtEpochInfo,'String','Epoch: -/-');
        set(Hh.btnSpec,'String','Spectrum');
        if isfield(Hh,'edtWin') && ishghandle(Hh.edtWin)
            set(Hh.edtWin,'String',sprintf('%.0f %.0f',-S.xShift,S.xShift));
        end
    end

    function refreshLists(S, Hh)
        set(Hh.lbPending,'String', cellstr(S.pending));
        set(Hh.lbDone,'String', cellstr(S.done));
        if ~isempty(S.pending), set(Hh.lbPending,'Value',1); end
    end

    function enableEpochUI(Hh, tf)
        en = onoff(tf);
        set(Hh.btnPrev,'Enable',en);
        set(Hh.btnNext,'Enable',en);
        set(Hh.btnSpec,'Enable',en);
        set(Hh.ckExclude,'Enable',en);
        set(Hh.btnAvg,'Enable',en);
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

    function P = pack(S,Hh)
        P = struct('S',S,'H',Hh);
    end

    function s = list2str(vec)
        if isempty(vec), s = ""; return; end
        s = sprintf('%d,', vec(:));
        s = string(s(1:end-1));
    end

    function y = tern(cond,a,b)
        if cond, y=a; else, y=b; end
    end
end % END outer function

% -------- Epoching helper (file-scoped local function) --------
function E = epochData(data, onsets, preS, postS)
% data: [samples x channels] or [samples x 1]
% returns E: [T x C x nEpoch]
    if isempty(data) || isempty(onsets), E = []; return; end
    if isvector(data), data = data(:); end
    [N,C] = size(data);
    T = preS + postS + 1;
    keep = onsets(onsets-preS>=1 & onsets+postS<=N);
    nE = numel(keep);
    if nE==0, E = []; return; end
    E = zeros(T, C, nE);
    for i=1:nE
        idx = (keep(i)-preS):(keep(i)+postS);
        E(:,:,i) = data(idx, :);
    end
end

% -------- PSD helper (file-scoped local function) --------
function [Y, X] = computePSD(epochMat, fs)
% epochMat: [T x C], returns channelwise magnitude spectrum stacked by columns
% Simple periodogram (no dependencies).
    if isvector(epochMat), epochMat = epochMat(:); end
    [T,C] = size(epochMat);
    nfft = 2^nextpow2(T);
    f = (0:nfft-1)*(fs/nfft);
    half = 1:floor(nfft/2);
    Y = zeros(numel(half), C);
    for c=1:C
        x = epochMat(:,c);
        Xfft = fft(x-mean(x), nfft);
        P = abs(Xfft/nfft).^2;
        Y(:,c) = P(half).';
    end
    X = f(half).';
end
