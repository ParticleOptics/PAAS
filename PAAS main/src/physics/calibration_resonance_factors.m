function result = calibration_resonance_factors(inst,scan_file,period_data)
% Correct each calibration step relative to its explicitly assigned N2 scan.
% This function is deliberately restricted to instrument 005.
folder=get_frequency_scan_folder(inst);
[~,name,ext]=fileparts(scan_file);
p=fit_resonance_r2(fullfile(folder,[name ext]));
result=struct('instrument_id',inst,'mode','scan_anchored_temperature', ...
    'reference',p,'source_n2_fraction',1,'target_n2_fraction',1, ...
    'factor',nan(size(period_data)),'mean_f0_hz',nan(size(period_data)));
for i=1:numel(period_data)
    step=period_data{i};
    if isempty(step)
        warning('PAAS:EmptyCalibrationStep','Calibration step %d is empty; its correction remains NaN.',i);
        continue
    end
    [factor,f0]=paas_resonance_factor(p.f0,p.Q,p.temperature_c,1,step.Temperature,step.Laser_Frequency,1);
    if any(~isfinite(factor)), error('Invalid temperature or frequency in calibration step.'); end
    result.factor(i)=mean(factor);
    result.mean_f0_hz(i)=mean(f0);
end
end
