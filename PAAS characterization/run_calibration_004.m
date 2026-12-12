%% PAAS-4L-02-004: 10 December 2026, 445 and 515 nm
% Press Run. If intervals are missing, select background and eight steps.
% The selections are saved in calibration_periods.json for subsequent runs.
calibration_dataset_date = "2026_12_10_004";
% Set true to reselect intervals; leave unset to use the JSON intervals.
clear calibration_select_periods_interactively
calibration_copy_to_clipboard = false;
run(fullfile(fileparts(mfilename('fullpath')),'PAAS_NO2_calibration.m'));
