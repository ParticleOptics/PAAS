function test_scan_anchored_resonance()
root=fileparts(fileparts(mfilename('fullpath')));addpath(genpath(root),'-begin');
% A fixed, temporary manifest keeps this test independent of campaign files.
folder=tempname;mkdir(folder);folder_cleanup=onCleanup(@()rmdir(folder,'s'));
scan_time=["2024-03-20 12:00:00";"2025-08-14 12:00:00"; ...
    "2026-04-15 12:00:00";"2026-05-22 12:00:00"];
a=table(scan_time,["air1.csv";"air2.csv";"n2a.csv";"n2b.csv"], ...
    ones(4,1),515*ones(4,1),[0;0;1;1],[23;26;24;27], ...
    [3200;3202;3270;3272],[22;21;23;22], ...
    'VariableNames',{'scan_time','source_file','scan_id','wavelength_nm', ...
    'carrier_n2_fraction','temperature_c','f0_hz','Q'});
writetable(a,fullfile(folder,'resonance_anchors.csv'));
c=struct('mode','scan_anchored_temperature','anchor_file','resonance_anchors.csv', ...
    'period',{{'2024-03-20 00:00:00','2027-01-01 00:00:00'}}, ...
    'wavelengths_nm',[405 473 515 520 660 785],'window_change','2025-11-18 00:00:00');
cfg=struct('instrument_id','PAAS_4L_02_005','frequency_scan_results_folder',folder,'resonance_corrections',c);
TimeStamp=datetime({'2025-11-17';'2025-11-18';'2026-02-01';'2026-04-01'},'TimeZone','UTC+2');
p=table(TimeStamp,25*ones(4,1),3200*ones(4,1),405*ones(4,1), ...
    'VariableNames',{'TimeStamp','Temperature','Laser_Frequency','Laser_WaveLength'});
b=add_resonance_response_factors(p,cfg);
assert(isequal(b.Resonance_Anchor_Index,[2;3;3;3]));
at=datetime(a.scan_time,'InputFormat','yyyy-MM-dd HH:mm:ss','TimeZone','UTC+2');
p.TimeStamp=at([1 2 3 4]);p.Temperature=a.temperature_c([1 2 3 4]);
b=add_resonance_response_factors(p,cfg);
assert(isequal(b.Resonance_Anchor_Index,[1;2;3;4]));
expected=a.f0_hz([1 2 3 4])./paas_dry_sound_speed(p.Temperature,a.carrier_n2_fraction([1 2 3 4])).*paas_dry_sound_speed(p.Temperature,0);
assert(max(abs(b.Resonance_Frequency_Hz-expected))<1e-9);
[F,f]=paas_resonance_factor(3200,22,25,1,25,3200,1);assert(F==1 && f==3200);
F=paas_resonance_factor(3200,22,25,0,25,3220,0);assert(abs(F-sqrt(1+(44*20/3200)^2))<1e-12);
cfg.instrument_id='PAAS_4L_02_004';
try, add_resonance_response_factors(p,cfg);error('Expected restriction');catch e,assert(strcmp(e.identifier,'PAAS:UnsupportedInstrument'));end
try, get_frequency_scan_folder('PAAS_4L_02_004');error('Expected restriction');catch e,assert(strcmp(e.identifier,'PAAS:UnsupportedInstrument'));end
% Recover known R^2 Lorentzian; legacy stored fit is intentionally wrong.
frequency=(3050:5:3350)';R=sqrt(2./(1+(2*22*(frequency-3205)/3205).^2));mean_temperature=25;
fit_parameters=struct('f0',3100,'Q',12);file=[tempname '.mat'];save(file,'frequency','R','mean_temperature','fit_parameters');cleanup=onCleanup(@()delete(file));
fit=fit_resonance_r2(file);assert(abs(fit.f0-3205)<1e-4 && abs(fit.Q-22)<1e-4);
fprintf('PASS: scan anchors, window boundary, carrier conversion, instrument restriction and synthetic R^2 fit.\n');
end
