function test_calibration_resonance_data(datafolder)
% Optional integration check using local raw calibrations and reference scans.
% Set frequency_scan_results_folder in local_config.json before running.
root=fileparts(fileparts(mfilename('fullpath')));addpath(genpath(root),'-begin');
% All explicitly assigned calibration scans and actual steps, without saving production outputs.
db=jsondecode(fileread(fullfile(fileparts(root),'PAAS characterization','calibration_periods.json')));
names=fieldnames(db.datasets);checked=0;
for k=1:numel(names)
    d=db.datasets.(names{k});
    if ~isfield(d,'do_frequency_correction') || ~d.do_frequency_correction,continue,end
    raw=readtimetable(fullfile(datafolder,d.filename));
    periods=NaT(numel(d.NO2_periods),2);
    for j=1:numel(d.NO2_periods),periods(j,:)=datetime(d.NO2_periods{j});end
    steps=cell(numel(d.wavelength),size(periods,1));
    for i=1:numel(d.wavelength)
        for j=1:size(periods,1)
            mask=raw.TimeStamp>periods(j,1)&raw.TimeStamp<periods(j,2)&raw.Laser_WaveLength==d.wavelength(i);
            steps{i,j}=raw(mask,:);
        end
    end
    result=calibration_resonance_factors('PAAS_4L_02_005',d.freq_scan,steps);
    occupied=~cellfun(@isempty,steps);
    assert(all(isfinite(result.factor(occupied)))&&all(result.factor(occupied)>=1));
    assert(all(isnan(result.factor(~occupied))));
    fprintf('%s: f0 %.3f, Q %.3f, factors %.5f--%.5f\n',names{k},result.reference.f0,result.reference.Q,min(result.factor,[],'all'),max(result.factor,[],'all'));
    checked=checked+1;
end
assert(checked>10);
fprintf('PASS: finite resonance corrections for %d calibration datasets.\n',checked);
end
