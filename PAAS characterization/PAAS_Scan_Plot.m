%% Photoacoustic Frequency Scan Plot
% Input     csv-file with PAAS scans
% Generates plot per scan that is saved in "outputfolder"
% Fits an ordinary Lorentzian to R^2 and saves f0 and Q=f0/FWHM.
% Displays measured R and the square root of the fitted R^2 curve.
% Optionally review and add each fitted scan to resonance_anchors.csv.

script_root=fileparts(mfilename('fullpath'));
addpath(fullfile(script_root,'..','PAAS main','src','physics'));

homeDir = char(java.lang.System.getProperty('user.home'));
datafolder   = fullfile(homeDir,'/Documents/Instruments/PAAS/PAAS-4L-02-005/Characterisation/Frequency scans/data/');
outputfolder = fullfile(homeDir,'/Documents/Instruments/PAAS/PAAS-4L-02-005/Characterisation/Frequency scans/plots');

filename = 'paas_005_scan_261203.csv';

% Interactive anchor review is for PAAS-4L-02-005 only.
% Set false for plot-only or unattended batch runs.
review_anchors = false;
anchor_file = fullfile(outputfolder,'resonance_anchors.csv');

split_and_plot_frequency_scans(datafolder, filename, outputfolder, review_anchors, anchor_file)


%% helper function
function split_and_plot_frequency_scans(datafolder, dataname, outputfolder, review_anchors, anchor_file)

%% ------------------------------------------------
% Load data
%% ------------------------------------------------
filepath = fullfile(datafolder,dataname);
paas_scan = readtimetable(filepath);
if review_anchors && ~startsWith(dataname,'paas_005_scan_')
    error('Anchor review is currently enabled only for PAAS-4L-02-005 scans.');
end
if ~isfolder(outputfolder),mkdir(outputfolder);end

%% Extract variables
frequency_scan = paas_scan.Laser_Frequency;
R_scan         = paas_scan.R;
alpha_scan     = paas_scan.PhaseAngleXY;
lockin_phase   = paas_scan.Lockin_Phasing;
laser_wl       = paas_scan.Laser_WaveLength;
time           = paas_scan.TimeStamp;
temp           = paas_scan.Temperature;

alpha_scan_corr = alpha_scan - lockin_phase;

%% ------------------------------------------------
% Detect scan boundaries
%% ------------------------------------------------
scan_start = [1; find(diff(frequency_scan) < 0) + 1];
scan_end   = [scan_start(2:end)-1; length(frequency_scan)];

n_scans = length(scan_start);

fprintf('Detected %d scans\n',n_scans)

% Keep small scan sets visible for inspection and arrange them on screen.
% Larger batches retain the original behaviour: plots are exported and
% closed immediately to avoid filling the desktop with figure windows.
keep_figures_open = n_scans < 5;

if keep_figures_open
    screen = get(groot,'ScreenSize');
    margin = 40;
    gap = 20;

    n_cols = ceil(sqrt(n_scans));
    n_rows = ceil(n_scans/n_cols);

    available_width = screen(3) - 2*margin - (n_cols-1)*gap;
    available_height = screen(4) - 2*margin - (n_rows-1)*gap;
    fig_width = min(700, floor(available_width/n_cols));
    fig_height = min(520, floor(available_height/n_rows));

    grid_width = n_cols*fig_width + (n_cols-1)*gap;
    grid_height = n_rows*fig_height + (n_rows-1)*gap;
    grid_left = screen(1) + floor((screen(3)-grid_width)/2);
    grid_bottom = screen(2) + floor((screen(4)-grid_height)/2);
end

%% ------------------------------------------------
% Loop scans
%% ------------------------------------------------
for s = 1:n_scans

    idx = scan_start(s):scan_end(s);

    freq  = frequency_scan(idx);
    dfreq = diff(freq); dfreq = dfreq(1);
    R     = R_scan(idx);
    alpha = alpha_scan_corr(idx);
    wl    = round(mode(laser_wl(idx)));
    temp_mean = mean(temp(idx));

    %% Plot
    if keep_figures_open
        col = mod(s-1,n_cols);
        row_from_top = floor((s-1)/n_cols);
        fig_left = grid_left + col*(fig_width+gap);
        fig_bottom = grid_bottom + ...
            (n_rows-1-row_from_top)*(fig_height+gap);
        fig_position = [fig_left fig_bottom fig_width fig_height];
    else
        fig_position = [300 300 650 500];
    end

    fig = figure('Color','w', ...
        'Position',fig_position, ...
        'Name',sprintf('Frequency scan %d/%d',s,n_scans), ...
        'NumberTitle','off');

    yyaxis right
    p1 = plot(freq,R,'-ok','MarkerFaceColor','k',...
        'MarkerSize',5,'LineWidth',2); hold('on')

    ylabel('Photoacoustic Signal (V)',...
        'FontSize',16,'FontWeight','bold')

    set(gca,'ycolor','k')

    yyaxis left
    plot(freq,alpha,'-ob','MarkerFaceColor','b',...
        'MarkerSize',5,'LineWidth',2)

    ylabel('Phase Angle (°)',...
        'FontSize',16,'FontWeight','bold')

    xlabel('Frequency (Hz)',...
        'FontSize',16,'FontWeight','bold')

    grid on
    set(gca,'FontSize',14,'LineWidth',2)

    %% Fit
    fit_input=struct('frequency',freq,'R',R,'mean_temperature',temp_mean);
    fit_result=fit_resonance_r2(fit_input);
    f0=fit_result.f0;
    Q=fit_result.Q;
    amp=fit_result.amplitude; % Peak R^2 in V^2.
    f_fit=linspace(min(freq),max(freq),2000);
    R2_fit=amp./(1+(2*Q*(f_fit-f0)/f0).^2);
    R_fit=sqrt(R2_fit); % Plot amplitude in V, not squared amplitude.

    % fitted curve
    yyaxis right
    p2 = plot(f_fit, R_fit, '-r','LineWidth',2);
    xline(f0,'--k','HandleVisibility','off','LineWidth',2)
    xlim([min(freq), max(freq)])

    width = f0/Q;

    legend([p1 p2],...
        {sprintf('Measurement (LockIn phase %.0f)',lockin_phase(1)),...
         sprintf('Fit to R^2: f_0 = %.2f Hz, FWHM_{R^2} = %.2f Hz, Q = %.2f',f0,width,Q)},...
        'Location','northoutside','FontSize',14)

    %% ------------------------------------------------
    % Build filenames
    %% ------------------------------------------------
    t0 = time(idx(1));
    date_str = datestr(t0,'yyyymmdd');
    time_str = datestr(t0,'HHMMSS');
    [~,name,~] = fileparts(dataname);
    dfreq_rounded = round(dfreq);

    outname_plot = sprintf('FreqScan_%s_%s_%dnm_%02dHz.png',...
        date_str,time_str,wl,dfreq_rounded);
    outpath_plot = fullfile(outputfolder,outname_plot);

    outname_data = sprintf('FreqScan_%s_%s_%dnm_%02dHz.mat',...
        date_str,time_str,wl,dfreq_rounded);
    outpath_data = fullfile(outputfolder,outname_data);

    %% Export plot
    exportgraphics(fig,outpath_plot,'Resolution',300)

    %% Save scan and fit parameters
    scan_data = struct();
    scan_data.frequency = freq;
    scan_data.R = R;
    scan_data.alpha = alpha;
    scan_data.R_fit = R_fit;
    scan_data.R2_fit = R2_fit;
    scan_data.f_fit = f_fit;
    scan_data.fit_parameters.offset = 0;
    scan_data.fit_parameters.model = 'ordinary_lorentzian_R2';
    scan_data.fit_parameters.fit_quantity = 'R_squared';
    scan_data.fit_parameters.amplitude_units = 'V^2';
    scan_data.fit_parameters.r_squared = fit_result.r2;
    scan_data.fit_parameters.amplitude = amp;
    scan_data.fit_parameters.f0 = f0;
    scan_data.fit_parameters.width = width;
    scan_data.fit_parameters.Q = Q;
    scan_data.mean_temperature = temp_mean;
    scan_data.laser_wavelength = wl;

    save(outpath_data,'-struct','scan_data')

    if review_anchors
        review_anchor(fig,anchor_file,dataname,s,t0,wl,fit_result);
    end
    if ~keep_figures_open && isgraphics(fig)
        close(fig)
    end

end

end



function review_anchor(fig,file,source,scan_id,t0,wl,p)
% Review every scan explicitly: no gas assignment or fit acceptance is inferred.
figure(fig);drawnow;
message=sprintf(['Scan %d, %d nm, %s\nf0 = %.2f Hz, Q = %.2f, fit R-squared = %.4f\n' ...
    'Inspect the plotted fit. Add this scan as a resonance reference?'], ...
    scan_id,wl,datestr(t0,'yyyy-mm-dd HH:MM:SS'),p.f0,p.Q,p.r2);
if p.f0-p.f0/(2*p.Q)<min(p.frequency) || p.f0+p.f0/(2*p.Q)>max(p.frequency)
    message=sprintf('%s\nCAUTION: the scan does not cover both half-maximum crossings.',message);
end
choice=questdlg(message,'Review resonance anchor','Add anchor','Skip','Skip');
if ~strcmp(choice,'Add anchor'),return;end
choice=questdlg('Which carrier gas was used for this scan?', ...
    'Scan carrier gas','Air / All-in-Gas','NO2 in N2','Mixture','Air / All-in-Gas');
if isempty(choice),return;end
switch choice
    case 'Air / All-in-Gas'
        fraction=0;
    case 'NO2 in N2'
        fraction=1;
    otherwise
        answer=inputdlg({'NO2-in-N2 bottle fraction (0 to 1); remainder synthetic air:'}, ...
            'Carrier-gas mixture',[1 65],{''});
        if isempty(answer),return;end
        fraction=str2double(answer{1});
        if ~isscalar(fraction) || ~isfinite(fraction) || fraction<0 || fraction>1
            errordlg('Enter a fraction between 0 and 1. Anchor not saved.','Invalid mixture');return
        end
end
stamp=string(datestr(t0,'yyyy-mm-dd HH:MM:SS'));
row=table(stamp,string(source),scan_id,wl,fraction,p.temperature_c,p.f0,p.Q, ...
    'VariableNames',{'scan_time','source_file','scan_id','wavelength_nm', ...
    'carrier_n2_fraction','temperature_c','f0_hz','Q'});
try
    status=update_resonance_anchor(file,row,false);
    if strcmp(status,'exists')
        choice=questdlg('This source scan is already an anchor. Replace its saved fit and gas assignment?', ...
            'Existing anchor','Replace','Keep existing','Keep existing');
        if ~strcmp(choice,'Replace'),return;end
        status=update_resonance_anchor(file,row,true);
    end
    fprintf('Anchor %s: %s, scan %d (%d nm). File: %s\n',status,source,scan_id,wl,file);
    fprintf('Rerun the ambient analysis to apply the updated reference table.\n');
catch err
    errordlg(err.message,'Anchor not saved');
    warning('PAAS:AnchorNotSaved','%s',err.message);
end
end
