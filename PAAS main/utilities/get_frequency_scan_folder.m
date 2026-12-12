function folder = get_frequency_scan_folder(inst)
% Operational correction remains restricted to 005; paths are machine-local.
inst=matlab.lang.makeValidName(strrep(char(inst),'_','-'));
if ~strcmp(inst,'PAAS_4L_02_005')
    error('PAAS:UnsupportedInstrument','Scan-anchored correction is enabled only for PAAS-4L-02-005.');
end
paths=get_local_instrument_paths(inst,{'frequency_scan_results_folder'});
folder=paths.frequency_scan_results_folder;
if ~isfolder(folder)
    error('PAAS:MissingScanFolder','Frequency scan results folder does not exist: %s',folder);
end
end
