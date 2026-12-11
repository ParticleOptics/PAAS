%% PAAS NO2 CALIBRATION ANALYSIS
% This script loads NO2 calibration measurement data and applies the
% configured analysis workflow.
%
% The following parameters are loaded from the dataset entry in
% calibration_periods.json:
%   - filename             : calibration data file name
%   - do_phase_correction  : whether to apply phase correction
%   - phase_angle_target   : target phase angle for phase rotation
%   - wavelength           : laser wavelengths used in this dataset
%   - NO2_Cabs             : NO2 absorption cross sections for configured wavelengths
%   - NO2_conc_per_step_ppb : supplied NO2 ppb per measurement interval (preferred)
%   - bottle_conc          : source ppb; legacy concentration fallback / provenance
%   - total_flow           : optional legacy total flow, scalar or per-step
%   - NO2_flow             : NO2 flow sequence for each measurement point
%   - freq_scan            : frequency scan file used for resonance correction
%   - background           : background time periods
%   - NO2_periods          : measurement time periods
%
% Configuration values that are not present in JSON fall back to hard-coded
% defaults here in the script.

if exist('calibration_dataset_date', 'var')
    clearvars -except calibration_dataset_date calibration_batch_dates calibration_batch_index
else
    clearvars
end
close all; clc;

%% CONFIGURATION
homeDir = char(java.lang.System.getProperty('user.home'));
folder       = fullfile(homeDir,'Documents/Instruments/PAAS/PAAS-4L-02-005/Characterisation/NO2 calibration/data/');
savefolder   = fullfile(homeDir,'Documents/Instruments/PAAS/PAAS-4L-02-005/Characterisation/NO2 calibration/plots/');
if exist('calibration_dataset_date', 'var')
    dataset_date = string(calibration_dataset_date);
else
    dataset_date = "2026_11_17_660nm";
end

select_periods_interactively = false; % Select intervals and preserve existing calibration settings.

% Quantum yield:
%   0.3 (Troe et al. 2000)
% Set to zero if quantum yield should not be corrected
yield = 0;


%% Load json file
% Get the folder of the currently running script
scriptFolder = fileparts(mfilename('fullpath'));
cd(scriptFolder);
addpath(genpath(fullfile(fileparts(scriptFolder),'PAAS main')));
calibration_instrument = 'PAAS_4L_02_005'; % This routine reads this instrument's data.

period_file  = 'calibration_periods.json';
db = jsondecode(fileread(period_file));
dataset_key = matlab.lang.makeValidName(dataset_date);
cfg = db.datasets.(dataset_key);

% Expand ~ in freq_scan path if present
if isfield(cfg,'freq_scan') && startsWith(cfg.freq_scan,'~')
    homeDir = char(java.lang.System.getProperty('user.home'));
    cfg.freq_scan = fullfile(homeDir,cfg.freq_scan(3:end));
end

% Load optional config from JSON entry
if isfield(cfg,'do_phase_correction')
    do_phase_correction = cfg.do_phase_correction;
else
    do_phase_correction = true;
end

if isfield(cfg,'phase_angle_target')
    phase_angle_target = cfg.phase_angle_target;
else
    phase_angle_target = 229+34;
end

if isfield(cfg,'do_frequency_correction')
    do_frequency_correction = cfg.do_frequency_correction;
else
    do_frequency_correction = false;
end

%% Load calibration data
paas = readtimetable(fullfile(folder,cfg.filename));
LockIn_phase_set = paas.Lockin_Phasing(1);
% Use the same microphone RH reference as the aerosol analysis. Keep the
% recorded complex components unchanged; normalise each sample in the fit.
science_config=jsondecode(fileread(fullfile(fileparts(scriptFolder), ...
    'PAAS main','config','instrument_config.json')));
mic_cfg=science_config.(calibration_instrument).instrument_defaults;
mic_cfg.instrument_id=calibration_instrument;
paas=add_microphone_rh_factors(paas,mic_cfg);
microphone_rh_correction_metadata=mic_cfg.microphone_rh_correction;


%% Remove points after laser switching
idx_change = find([false; diff(paas.Laser) ~= 0]);
idx_remove = unique([idx_change; idx_change+1; idx_change+2]);
idx_remove(idx_remove>height(paas)) = [];

paas(idx_remove,:) = [];

%% Optional phase correction
if do_phase_correction

    dphi = deg2rad(phase_angle_target - LockIn_phase_set);

    X_new = paas.X.*cos(dphi) - paas.Y.*sin(dphi);
    Y_new = paas.X.*sin(dphi) + paas.Y.*cos(dphi);

    paas.X = X_new;
    paas.Y = Y_new;

end

%% Interactive period picker (optional)
if select_periods_interactively

    figure
    plot(paas.TimeStamp, paas.R, '.-')
    
    ax = gca;
    ax.XLim = [min(paas.TimeStamp) max(paas.TimeStamp)];
    ax.XAxis.TickLabelFormat = 'yyyy-MM-dd HH:mm:ss';
    grid on
    title('Click start/end pairs')

    % Save timestamps as plain local wall-clock strings. This avoids the
    % timezone-conversion issues that can shift the selected calendar day on
    % older MATLAB versions while still preserving the exact times that were
    % clicked in the plot.
    data_tz = char(paas.TimeStamp.TimeZone);

    n_bg   = input('Number of background periods: ');
    n_meas = input('Number of measurement periods: ');

    period_bg  = strings(n_bg,2);
    period_meas = strings(n_meas,2);

    disp('Select BACKGROUND periods')

    ax = gca;  % get axis once
    data_dnum = datenum(paas.TimeStamp);
    for i = 1:n_bg
    
        [x,~] = ginput(2);
    
        % Use the closest actual timestamp in the dataset rather than raw
        % graphics x-values. This avoids the year-0002 conversion issue when
        % date numbers are interpreted incorrectly by MATLAB.
        [~, idx1] = min(abs(data_dnum - x(1)));
        [~, idx2] = min(abs(data_dnum - x(2)));
        t1 = paas.TimeStamp(idx1);
        t2 = paas.TimeStamp(idx2);
    
        period_bg(i,:) = [string(t1,'yyyy-MM-dd HH:mm:ss'), ...
                          string(t2,'yyyy-MM-dd HH:mm:ss')];
    
    end

    disp('Select MEASUREMENT periods')

    for i = 1:n_meas

        [x,~] = ginput(2);
    
        [~, idx1] = min(abs(data_dnum - x(1)));
        [~, idx2] = min(abs(data_dnum - x(2)));
        t1 = paas.TimeStamp(idx1);
        t2 = paas.TimeStamp(idx2);

        period_meas(i,:) = [string(t1,'yyyy-MM-dd HH:mm:ss'), ...
                            string(t2,'yyyy-MM-dd HH:mm:ss')];

    end

    % Save to JSON
    new_entry = cfg; % Preserve scientific settings when updating intervals.
    new_entry.background = period_bg;
    new_entry.NO2_periods = period_meas;
    resolve_no2_concentrations(new_entry,n_meas); % Reject stale concentration counts.
    if any(datetime(period_bg(:,2))<=datetime(period_bg(:,1))) || ...
            any(datetime(period_meas(:,2))<=datetime(period_meas(:,1)))
        error('PAAS:InvalidCalibrationPeriods','Each selected interval must have a positive duration.');
    end

    if isfile(period_file)

        db = jsondecode(fileread(period_file));

    else

        db.datasets = struct();

    end

    dataset_key = matlab.lang.makeValidName(dataset_date);
    db.datasets.(dataset_key) = new_entry;

    fid = fopen(period_file,'w');
    fprintf(fid,'%s',jsonencode(db,'PrettyPrint',true));
    fclose(fid);

    cfg = new_entry;
    cfg.background = cellstr(period_bg);
    cfg.background = mat2cell(cfg.background,ones(n_bg,1),2);
    cfg.NO2_periods = cellstr(period_meas);
    cfg.NO2_periods = mat2cell(cfg.NO2_periods,ones(n_meas,1),2);
    disp("Periods saved to JSON")

end

%% Load periods from JSON

% The JSON stores the exact wall-clock timestamps chosen in the plot. Reading
% them back without timezone conversion preserves the annotated date/day that
% was clicked, which is what we want for calibration selections.

% --- Fix structure if flattened (single period case)
bg = cfg.background;
if iscell(bg) && ischar(bg{1})
    bg = {bg};   % wrap into 1×1 cell containing the pair
end

% BG periods
n = numel(bg);
BG_periods = NaT(n,2);
for i = 1:n
    
    pair = bg{i};
    
    BG_periods(i,1) = datetime(pair{1}, 'InputFormat','yyyy-MM-dd HH:mm:ss');
    BG_periods(i,2) = datetime(pair{2}, 'InputFormat','yyyy-MM-dd HH:mm:ss');

end

% NO2 periods
n = numel(cfg.NO2_periods);
NO2_periods = NaT(n,2);
for i = 1:n
    
    pair = cfg.NO2_periods{i};
    
    NO2_periods(i,1) = datetime(pair{1}, 'InputFormat','yyyy-MM-dd HH:mm:ss');
    NO2_periods(i,2) = datetime(pair{2}, 'InputFormat','yyyy-MM-dd HH:mm:ss');

end

% Resolve once for both diagnostics and absorption calculations.
[NO2_ppb, concentration_source] = resolve_no2_concentrations(cfg,size(NO2_periods,1));

%% Split lasers automatically
unique_wl = unique(paas.Laser_WaveLength);
n_laser = numel(unique_wl);

for i = 1:n_laser
    laser_data{i} = paas(paas.Laser_WaveLength==unique_wl(i),:);
end

%% Plot phase-corrected signal and selected calibration periods
% X has already been rotated above when phase correction is enabled. Plot
% X/Power rather than R/Power so that the sign of the background-corrected
% response remains visible.
h_phase_signal = figure('Units','centimeters', ...
    'Position',[2 2 30 max(12,8*n_laser)],'Color','w');
tiledlayout(n_laser,1,'TileSpacing','compact','Padding','compact')

for i = 1:n_laser
    nexttile
    hold on

    temp = laser_data{i};
    phase_corrected_signal = temp.X ./ temp.Power;
    if ismember('Microphone_RH_Factor',temp.Properties.VariableNames)
        phase_corrected_signal=phase_corrected_signal.*temp.Microphone_RH_Factor;
    end

    % Use an approximately one-minute moving window while allowing for
    % different logging intervals between calibration files.
    dt_seconds = seconds(median(diff(temp.TimeStamp),'omitnan'));
    if isempty(dt_seconds) || ~isfinite(dt_seconds) || dt_seconds <= 0
        rolling_window = 1;
    else
        rolling_window = max(1,round(60/dt_seconds));
    end
    signal_rolling = movmean(phase_corrected_signal,rolling_window, ...
        'omitnan');

    plot(temp.TimeStamp,phase_corrected_signal,'.', ...
        'Color',[0.45 0.45 0.45], ...
        'MarkerSize',7, ...
        'DisplayName','Phase-corrected X / power')
    plot(temp.TimeStamp,signal_rolling,'k-', ...
        'LineWidth',1.8, ...
        'DisplayName','~1 min rolling mean')

    % Shade every configured background interval.
    for j = 1:size(BG_periods,1)
        if j == 1
            bg_visibility = 'on';
        else
            bg_visibility = 'off';
        end
        xregion(BG_periods(j,1),BG_periods(j,2), ...
            'FaceColor',[0.30 0.45 0.70], ...
            'FaceAlpha',0.14, ...
            'EdgeColor','none', ...
            'DisplayName','Background', ...
            'HandleVisibility',bg_visibility);
    end

    % Label supplied concentrations; optional flow metadata is not the analysis input.
    period_colors = lines(max(1,size(NO2_periods,1)));
    for j = 1:size(NO2_periods,1)
        xregion(NO2_periods(j,1),NO2_periods(j,2), ...
            'FaceColor',period_colors(j,:), ...
            'FaceAlpha',0.14, ...
            'EdgeColor','none', ...
            'DisplayName',sprintf('%.6g ppb NO_2',NO2_ppb(j)));
    end

    grid on
    box on
    ylabel('X / power [V W^{-1}]')
    title(sprintf('%d nm',round(unique_wl(i))))
    set(gca,'FontSize',12,'LineWidth',1.2)
    legend('Location','best','Box','off')
end

xlabel('Local time')
sgtitle(sprintf('Phase-corrected signal and selected periods (%s)', ...
    strrep(dataset_date,'_','\_')))

exportgraphics(h_phase_signal,fullfile(savefolder, ...
    sprintf('Phase_corrected_signal_%s.png',dataset_date)), ...
    'Resolution',300)

%% Plot phase angle
figure('Units','centimeters','Position',[2 20 22 15])
for i = 1:n_laser
    plot(atan2d(laser_data{i}.Y,laser_data{i}.X),laser_data{i}.Babs,'o','Color',wavelength2color(laser_data{i}.Laser_WaveLength(1))); hold on
end
grid on; box on
set(gca,'FontSize',15,'LineWidth',1.5)
xlabel('Phase angle'); ylabel('Uncorrected b_{abs}')


%% Extract background data
for i = 1:n_laser

    T = laser_data{i};

    % Combine every configured background block. Recent ramp calibrations
    % bracket the concentration sequence with background measurements so that
    % any warm-up or baseline drift is represented in the calibration rather
    % than silently discarding the final background block.
    mask = false(height(T),1);
    for j = 1:size(BG_periods,1)
        mask = mask | (T.TimeStamp > BG_periods(j,1) & ...
                       T.TimeStamp < BG_periods(j,2));
    end

    BG{i} = T(mask,:);

end

%% Extract measurement periods
n_periods = size(NO2_periods,1);

for p = 1:n_periods

    for i = 1:n_laser

        T = laser_data{i};

        mask = T.TimeStamp > NO2_periods(p,1) & ...
               T.TimeStamp < NO2_periods(p,2);

        period_data{i,p} = T(mask,:);

    end

end

%% Compute background corrected complex signal and uncertainty

for i = 1:n_laser

    bg = BG{i};

    % Individual complex samples
    z_bg = bg.X./bg.Power + 1i*bg.Y./bg.Power;
    if ismember('Microphone_RH_Factor',bg.Properties.VariableNames)
        z_bg=z_bg.*bg.Microphone_RH_Factor;
    end

    % Mean background
    BG_complex = mean(z_bg);

    % Standard error of background mean
    BG_sem = std(z_bg) ./ sqrt(length(z_bg));

    for p = 1:n_periods

        T = period_data{i,p};

        % Individual complex samples
        z = T.X./T.Power + 1i*T.Y./T.Power;
        if ismember('Microphone_RH_Factor',T.Properties.VariableNames)
            z=z.*T.Microphone_RH_Factor;
        end

        % Mean signal
        S = mean(z);

        % Standard error of signal mean
        S_sem = std(z) ./ sqrt(length(z));

        % Background-corrected complex signal
        Z_corr = S - BG_complex;

        % Magnitude (your current quantity)
        S_corr(i,p) = abs(Z_corr);

        % -------------------------------------------------
        % Uncertainty propagation
        % -------------------------------------------------

        % Uncertainty of corrected complex value
        Z_sem = sqrt(S_sem.^2 + BG_sem.^2);

        % Convert complex uncertainty to magnitude uncertainty
        %
        % For small uncertainties:
        % σ(|Z|) ≈ σ(Z)
        %
        S_corr_std(i,p) = abs(Z_sem);

    end
end

%% Gas properties and quantum yield
NO2_Cabs      = cfg.NO2_Cabs;
wavelength    = cfg.wavelength;

T = 273.15+mean(paas.Temperature)+5;     % temperature in K (assuming 5°C higher temperature in the cell)
%T = 273.15 + 20;
p = 1013.25;                             % pressure in mbar


%% Optional frequency correction
if do_frequency_correction

    resonance_correction_metadata = calibration_resonance_factors( ...
        calibration_instrument,cfg.freq_scan,period_data);
    S_corr = S_corr .* resonance_correction_metadata.factor;
    S_corr_std = S_corr_std .* resonance_correction_metadata.factor;
    hFig=figure('Color','w');
    pscan=resonance_correction_metadata.reference;
    scatter(pscan.frequency,pscan.R.^2,18,'filled');hold on
    ff=linspace(min(pscan.frequency),max(pscan.frequency),400);
    plot(ff,pscan.amplitude./(1+(2*pscan.Q*(ff-pscan.f0)/pscan.f0).^2),'k-');
    xlabel('Modulation frequency [Hz]');ylabel('R^2');
    title(sprintf('Reference scan: f_0 = %.2f Hz, Q = %.2f',pscan.f0,pscan.Q));
    legend('Measured','Ordinary Lorentzian','Location','best');
    exportgraphics(hFig,fullfile(savefolder,sprintf('Frequency_correction_%s.png',dataset_date)), ...
        'Resolution',300);
else
    resonance_correction_metadata=struct('mode','disabled');
end



%% Plot timeseries
figure('Units','centimeters','Position',[26 20 22 15])
for i = 1:n_laser
    temp = laser_data{1,i};
    %plot(temp.TimeStamp, temp.Babs, '-ok', 'Color',wavelength2color(temp.Laser_WaveLength(1)), 'LineWidth',2, 'DisplayName',[num2str(temp.Laser_WaveLength(1)),' nm, uncorrected']); hold on;
    plot(temp.TimeStamp, temp.X./temp.Power, '-ok', 'Color',wavelength2color(temp.Laser_WaveLength(1)), 'LineWidth',2, 'DisplayName',[num2str(temp.Laser_WaveLength(1)),' nm, corrected']); hold on;
end
grid on
box on
set(gca,'FontSize',15,'LineWidth',1.5)
ylabel('Total signal [m^{-1}]')
legend();
% ---- Save figure ----
fname = fullfile(savefolder, ...
    sprintf('Calibration_timeseries_%s.png', dataset_date));
exportgraphics(gcf, fname, 'Resolution', 300);

%% Point calibration
cell_constant = nan(n_laser,1);

if strcmp(cfg.calibration_type,'point')

    for i = 1:n_laser

        wl = unique_wl(i);

        % Calculation of NO2 absorption coefficient 
        b_abs_NO2 = NO2_absorption(T, p, NO2_ppb, NO2_Cabs(wavelength==wl));
        % Correct for quantum yield for 405 nm
        if wl == 405
            b_abs_NO2 = b_abs_NO2 .* (1-yield);
        else
            b_abs_NO2 = b_abs_NO2;
        end

        C_cell = nanmean(S_corr(i,:) ./ b_abs_NO2');
        cell_constant(i) = C_cell;
        txt = sprintf('Cell constant at %d nm = %.0f\n', wl, C_cell);
        disp(txt)
    end

end


%% Ramped calibration
if strcmp(cfg.calibration_type,'ramped')

figure('Units','centimeters','Position',[2 3.5 46 17])
tiledlayout(1,2,'TileSpacing','compact','Padding','compact')

% Initialize data dump variable
calibration_data = struct([]);

for i = 1:n_laser
    nexttile
    hold on

    wl = unique_wl(i);
    color = wavelength2color(wl);

    % Calculation of NO2 absorption coefficient 
    b_abs_NO2 = NO2_absorption(T, p, NO2_ppb, NO2_Cabs(wavelength==wl));
    % Correct for quantum yield for 405 nm
    if wl == 405
        b_abs_NO2 = b_abs_NO2 .* (1-yield);
    else
        b_abs_NO2 = b_abs_NO2;
    end

    % Linear regression
    model = fitlm(b_abs_NO2,S_corr(i,:),'linear','intercept',true);

    scatter(b_abs_NO2,S_corr(i,:),45,...
        'MarkerEdgeColor',color,...
        'MarkerFaceColor','w',...
        'LineWidth',1.2)

    % Draw the regression over the full range of the measured absorption
    % coefficients. A fixed upper limit of 450e-6 m^-1 truncated the 405 nm
    % fit line even though the higher-concentration points were included in
    % the regression.
    x_fit = linspace(0,1.05*max(b_abs_NO2),200);

    intercept = model.Coefficients(1,1).Estimate;
    slope     = model.Coefficients(2,1).Estimate;
    slope_SE  = model.Coefficients.SE(2);

    plot(x_fit,slope*x_fit+intercept,...
        'Color',color,...
        'LineWidth',2)

    xlabel('NO_2 absorption coefficient [m^{-1}]')
    ylabel('PA signal [V W^{-1}]')

    legend(sprintf('C_{cell} = %.0f \\pm %.0f Vm W^{-1}',...
        slope,slope_SE),...
        'Location','northwest',...
        'Box','off','fontsize',16)

    title(sprintf('%d nm',wl),...
        'FontWeight','normal')

    grid on
    box on

    ax = gca;
    ax.FontSize = 14;
    ax.LineWidth = 1.4;
    ax.FontName = 'Helvetica';
    ax.GridAlpha = 0.15;
    ax.MinorGridAlpha = 0.08;
    ax.XMinorGrid = 'on';
    ax.YMinorGrid = 'on';
    ax.TickDir = 'out';

    % Save plot data
    calibration_data(i).wavelength = wl;

    % Measured calibration points
    calibration_data(i).b_abs_NO2  = b_abs_NO2;
    calibration_data(i).signal     = S_corr(i,:);
    calibration_data(i).signal_std = S_corr_std(i,:);
    
    % Fit curve
    calibration_data(i).x_fit = x_fit;
    calibration_data(i).y_fit = slope*x_fit + intercept;
    
    % Fit parameters
    calibration_data(i).cell_constant = slope;
    calibration_data(i).cell_constant_SE = slope_SE;
    calibration_data(i).intercept = intercept;
    cell_constant(i) = slope;

end

sgtitle(sprintf('NO_2 calibration (%s)',dataset_date),...
    'FontSize',14,...
    'FontWeight','normal')

exportgraphics(gcf,...
    fullfile(savefolder,...
    sprintf('Calibration_%s.png',dataset_date)),...
    'Resolution',300)

% Save plot data
save(fullfile(savefolder,...
    sprintf('Calibration_%s.mat',dataset_date)), ...
    'calibration_data','resonance_correction_metadata','microphone_rh_correction_metadata', ...
    'NO2_ppb','concentration_source')
end


%% Calibration summary and Numbers clipboard row
wavelength_nm = unique_wl(:);
attenuation_background_dB = nan(n_laser,1);
attenuation_NO2_dB = nan(n_laser,1);
n_background = zeros(n_laser,1);
n_NO2 = zeros(n_laser,1);

for i = 1:n_laser
    attenuation_background_dB(i) = mean( ...
        BG{i}.Powermeter_Attenuation, 'omitnan');
    n_background(i) = height(BG{i});

    attenuation_cells = cellfun(@(tbl) tbl.Powermeter_Attenuation, ...
        period_data(i,:), 'UniformOutput', false);
    attenuation_values = vertcat(attenuation_cells{:});
    attenuation_NO2_dB(i) = mean(attenuation_values, 'omitnan');
    n_NO2(i) = numel(attenuation_values);
end

calibration_summary = table(wavelength_nm, cell_constant, ...
    attenuation_background_dB, attenuation_NO2_dB, n_background, n_NO2, ...
    'VariableNames', {'Wavelength_nm', 'CellConstant', ...
    'Attenuation_Background_dB', 'Attenuation_NO2_dB', ...
    'N_Background', 'N_NO2'});

% Fixed calibration-history order followed by the Numbers Notes column.
fixed_wavelengths = [405, 473, 515, 660];
clipboard_fields = repmat({''}, 1, 2*numel(fixed_wavelengths) + 1);

for i = 1:height(calibration_summary)
    source_wavelength = calibration_summary.Wavelength_nm(i);
    if source_wavelength == 520
        destination = find(fixed_wavelengths == 515, 1);
        clipboard_fields{end} = ...
            'Green channel measured at 520 nm (not 515 nm).';
    else
        destination = find(fixed_wavelengths == source_wavelength, 1);
    end

    if ~isempty(destination)
        clipboard_fields{destination} = sprintf('%.0f', ...
            calibration_summary.CellConstant(i));
        clipboard_fields{numel(fixed_wavelengths) + destination} = ...
            sprintf('%.4f', calibration_summary.Attenuation_NO2_dB(i));
    end
end

calibration_row = array2table(str2double(clipboard_fields(1:8)), ...
    'VariableNames', {'C_405', 'C_473', 'C_515', 'C_660', ...
    'Atn_405_dB', 'Atn_473_dB', 'Atn_515_dB', 'Atn_660_dB'});
disp(calibration_row)
if ~isempty(clipboard_fields{end})
    fprintf('Note: %s\n', clipboard_fields{end})
end

copy_row_for_numbers(clipboard_fields)


%% FUNCTIONS
function copy_row_for_numbers(fields)
% Put one row on the clipboard as an HTML table for Apple Numbers.
plain_text = [strjoin(fields, char(9)), newline];

if ~ismac
    clipboard('copy', plain_text);
    return
end

html_cells = cellfun(@(value) ['<td>' value '</td>'], fields, ...
    'UniformOutput', false);
html_text = ['<table><tbody><tr>' strjoin(html_cells, '') ...
    '</tr></tbody></table>'];

jxa_script = sprintf([ ...
    'ObjC.import("AppKit");' ...
    'var pb=$.NSPasteboard.generalPasteboard;' ...
    'pb.clearContents;' ...
    'pb.setStringForType($(%s),$("public.html"));' ...
    'pb.setStringForType($(%s),$("public.utf8-plain-text"));'], ...
    jsonencode(html_text), jsonencode(plain_text));

jxa_file = [tempname, '.js'];
fid = fopen(jxa_file, 'w');
if fid == -1
    clipboard('copy', plain_text);
    warning('Could not create temporary clipboard helper; copied plain text.')
    return
end

cleanup_file = onCleanup(@() delete(jxa_file));
fprintf(fid, '%s', jxa_script);
fclose(fid);

[status, message] = system(sprintf('osascript -l JavaScript "%s"', ...
    jxa_file));
if status ~= 0
    clipboard('copy', plain_text);
    warning('Numbers clipboard formatting failed: %s', strtrim(message))
end
end

function b_abs_NO2 = NO2_absorption(T, p_mbar, NO2_ppb, NO2_Cabs)
%NO2_ABSORPTION Computes NO2 absorption coefficient in m^-1
%
% INPUTS:
%   T         - Temperature [K]
%   p_mbar    - Pressure [mbar]
%   NO2_ppb   - NO2 concentration [ppb] (can be vector)
%   NO2_Cabs  - Absorption cross section [cm^2 / molecule] (Vandaele)
%
% OUTPUT:
%   b_abs_NO2 - Absorption coefficient [1/m]

    % =========================
    % Physical constants (SI)
    % =========================
    N_a = 6.02214076e23;      % molecules/mol
    R   = 8.31446261815324;   % J/(mol·K)

    % =========================
    % Unit conversions
    % =========================
    p = p_mbar * 100;              % mbar → Pa
    chi_NO2 = NO2_ppb(:) * 1e-9;   % ppb → mole fraction (force column)

    % =========================
    % Convert Vandaele Cabs: cm^2 → m^2
    % =========================
    sigma = NO2_Cabs(:)' * 1e-4;   % [m^2/molecule], row vector

    % =========================
    % Air number density
    % =========================
    n_air = (N_a .* p) ./ (R .* T);   % molecules/m^3

    % =========================
    % NO2 number density
    % =========================
    n_NO2 = n_air .* chi_NO2;         % molecules/m^3

    % =========================
    % Absorption coefficient
    % =========================
    % Outer product: [time × wavelength] if vectors used
    b_abs_NO2 = n_NO2 * sigma;        % 1/m

end

function colorCode = wavelength2color(wavelength, varargin)

  % default arguments
  maxIntensity = 1;
  gammaVal = 0.8;
  colorSpace = 'rgb';

  for iargin=1:2:(nargin-1)
    switch varargin{iargin}
      case 'maxIntensity' 
        maxIntensity = varargin{iargin + 1};
      case 'gammaVal'
        gammaVal = varargin{iargin + 1};
      case 'colorSpace'
        switch varargin{iargin + 1}
          case 'rgb'
            colorSpace = 'rgb';
          case 'hsv'
            colorSpace = 'hsv';
          otherwise
            error('Invalid colorspace defined');
        end
      otherwise
        error('Invalid argument passed');
    end
  end

	function outputVal = adjust(inputVal, factor)

		if (inputVal == 0)
	  	outputVal = 0;
	  else
			outputVal = (inputVal * factor)^gammaVal;
	  end

	end

	if (wavelength >= 380) && (wavelength < 440)
		r = -(wavelength - 440) / (440 - 380);
    g = 0;
    b = 1;
	elseif (wavelength >= 440) && (wavelength < 490)
		r = 0;
 		g = (wavelength - 440) / (490 - 440);
    b = 1;
  elseif (wavelength >= 490) && (wavelength < 510)
  	r = 0;
    g = 1;
    b = -(wavelength - 510) / (510 - 490);
  elseif (wavelength >= 510) && (wavelength < 580)
  	r = (wavelength - 510) / (580 - 510);
    g = 1;
    b = 0;
  elseif (wavelength >= 580) && (wavelength < 645)
    r = 1;
    g = -(wavelength - 645) / (645 - 580);
    b = 0;
  elseif (wavelength >= 645) && (wavelength < 780)
    r = 1;
    g = 0;
    b = 0;
  else
  	r = 0;
    g = 0;
    b = 0;
  end
    
  if (wavelength >= 380) && (wavelength < 420)
  	factor = 0.3 + 0.7 * (wavelength - 380) / (420 - 380);
  elseif (wavelength >=  420) && (wavelength < 700)
    factor = 1;
  elseif (wavelength >= 700) && (wavelength < 780)
  	factor = 0.3 + 0.7 * (780 - wavelength) / (780 - 700);
  else
    factor = 0;
  end

  r = adjust(r, factor);
  g = adjust(g, factor);
  b = adjust(b, factor);

  rgbCode = [r, g, b];

  switch colorSpace
    case 'rgb'
      colorCode = rgbCode;
    case 'hsv'
      colorCode = rgb2hsv(rgbCode);
  end

  colorCode = colorCode * maxIntensity;

end

function [f0_fun,p,f0_arr] = compute_f0(datafolder,scan_files,NO2_fraction)

n_scans = length(scan_files);

f0_arr = zeros(n_scans,1);

for s = 1:n_scans

    load(fullfile(datafolder,scan_files{s}))

    f0_arr(s) = fit_parameters.f0;

end

p = polyfit(NO2_fraction(:),f0_arr,1);

f0_fun = @(x) polyval(p,x);

end

function [C_fun,C_unc] = compute_frequency_correction(datafolder,scan_files)

n_scans = length(scan_files);

df_all = [];

for s = 1:n_scans

    load(fullfile(datafolder,scan_files{s}))

    df_all = [df_all ; (f_fit - fit_parameters.f0)];

end

df_grid = linspace(min(df_all(:)),max(df_all(:)),500);

R_interp = nan(n_scans,length(df_grid));

for s = 1:n_scans

    load(fullfile(datafolder,scan_files{s}))

    df = f_fit - fit_parameters.f0;

    R_norm = R_fit./max(R_fit);

    R_interp(s,:) = interp1(df,R_norm,df_grid,'linear','extrap');

end

R_mean = mean(R_interp,1);
R_std  = std(R_interp,0,1);

C = 1./R_mean;

C_sigma = R_std./(R_mean.^2);

C_fun = @(df) interp1(df_grid,C,df,'linear','extrap');
C_unc = @(df) interp1(df_grid,C_sigma,df,'linear','extrap');

end
