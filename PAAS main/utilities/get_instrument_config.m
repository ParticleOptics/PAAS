function cfg = get_instrument_config(inst, camp)

% --- Load scientific config
root = fileparts(fileparts(mfilename('fullpath')));
C = load_json(fullfile(root,"config/instrument_config.json"));

% --- Load local config
L = load_json(fullfile(root,"config/local_config.json"));

% --- Extract scientific parameters
% Start from parameters shared by every campaign for this instrument,
% then let campaign-specific values override them when needed.
instrument_cfg = C.(inst);

if isfield(instrument_cfg, "instrument_defaults")
    cfg = instrument_cfg.instrument_defaults;
else
    cfg = struct();
end

campaign_cfg = instrument_cfg.(camp);
campaign_fields = fieldnames(campaign_cfg);

for i = 1:numel(campaign_fields)
    field = campaign_fields{i};
    cfg.(field) = campaign_cfg.(field);
end

cfg.instrument_id = inst;
if isfield(cfg,'resonance_corrections') && isfield(cfg.resonance_corrections,'mode')
    cfg.frequency_scan_results_folder = get_frequency_scan_folder(inst);
end

% --- Extract local parameters
local = L.(inst).(camp);

% --- Build paths
cfg.datafolder   = fullfile(local.data_root, local.data_subfolder);
cfg.outputfolder_plots = fullfile(local.output_root_plots);
cfg.outputfolder_data = fullfile(local.output_root_data);

% Output locations may not exist yet for a newly configured instrument.
if ~isfolder(cfg.outputfolder_plots)
    mkdir(cfg.outputfolder_plots);
end
if ~isfolder(cfg.outputfolder_data)
    mkdir(cfg.outputfolder_data);
end

end


function S = load_json(filename)
    fid = fopen(filename);
    raw = fread(fid, inf);
    fclose(fid);
    S = jsondecode(char(raw'));
end
