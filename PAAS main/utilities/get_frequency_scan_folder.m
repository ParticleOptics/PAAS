function folder = get_frequency_scan_folder(inst)
% Shared machine-local scan path; this correction is enabled only for 005.
if ~strcmp(inst,'PAAS_4L_02_005')
    error('PAAS:UnsupportedInstrument','Scan-anchored correction is enabled only for PAAS-4L-02-005.');
end
root = fileparts(fileparts(mfilename('fullpath')));
local = jsondecode(fileread(fullfile(root,'config','local_config.json')));
if ~isfield(local,inst) || ~isfield(local.(inst),'frequency_scan_results_folder')
    error('PAAS:MissingScanFolder','Set frequency_scan_results_folder for PAAS-4L-02-005 in local_config.json.');
end
folder = local.(inst).frequency_scan_results_folder;
if ~isfolder(folder)
    error('PAAS:MissingScanFolder','Frequency scan results folder does not exist: %s',folder);
end
end
