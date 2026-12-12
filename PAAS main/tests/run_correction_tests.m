function run_correction_tests
% Run portable checks without campaign data or local_config.json.
root=fileparts(fileparts(mfilename('fullpath')));addpath(genpath(root),'-begin');
test_start_filter;
test_resonance_corrections;
test_microphone_rh;
test_update_resonance_anchor;
test_scan_anchored_resonance;
test_no2_concentrations;
test_local_instrument_paths;
fprintf('All seven correction, calibration and path test groups passed.\n');
end
