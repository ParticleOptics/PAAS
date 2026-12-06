function test_microphone_rh
cfg=struct('instrument_id','PAAS_4L_02_005','microphone_rh_correction', ...
 struct('enabled',true,'rh_source','downstream','coefficient_db_per_rh_percent',.02,'reference_rh_percent',1.55392229887597));
c=cfg.microphone_rh_correction;
assert(microphone_rh_factor(c.reference_rh_percent,.02,c.reference_rh_percent)==1);
assert(abs(microphone_rh_factor(c.reference_rh_percent+10,.02,c.reference_rh_percent)-10^(-.01))<1e-12);
assert(all(isnan(microphone_rh_factor([NaN -1 100 Inf],.02,c.reference_rh_percent))));
t=datetime('2026-01-01')+minutes((0:30:120)');p=table(t,'VariableNames',{'TimeStamp'});
p.Laser=zeros(5,1);p.Laser_WaveLength=405*ones(5,1);p.Relay1=[-1;0;-1;0;-1];p.Relay2=[0;-1;0;-1;0];
p.Calibration_Gain=ones(5,1);p.Lockin_Gain=ones(5,1);p.Calbration_CellConstant=ones(5,1);p.Power=ones(5,1);
p.Humidity=[1;30;5;20;10];f=microphone_rh_factor(p.Humidity,.02,c.reference_rh_percent);
z=[12+8i;15+12i;12+8i;15+12i;12+8i];p.X=real(z)./f;p.Y=imag(z)./f;p.R=abs(z)./f;
a=add_microphone_rh_factors(p,cfg);assert(isequal(a.X,p.X));assert(isequal(a.Y,p.Y));
[b,phase]=calculate_b_abs(a,[-1 0;0 -1],3,6);assert(max(abs(b-3))<1e-12);assert(max(abs(phase-atan2d(4,3)))<1e-12);
a.Resonance_Correction_Factor=[1;2;1;3;1];b=calculate_b_abs(a,[-1 0;0 -1],3,6);assert(max(abs(b-[6 9]))<1e-12);
[bg,~]=compute_bg_statistics(a,[-1 0;0 -1],.5,6);assert(max(abs(bg.diff_BG_X_405(1:2)))<1e-12);
assert(isequaln(add_microphone_rh_factors(p,struct()),p));
bad=cfg;bad.instrument_id='PAAS_4L_02_004';
try,add_microphone_rh_factors(p,bad);error('No restriction');catch e,assert(strcmp(e.identifier,'PAAS:MicrophoneRHInstrument'));end
try,add_microphone_rh_factors(a,cfg);error('No protection');catch e,assert(strcmp(e.identifier,'PAAS:MicrophoneRHDuplicate'));end
p.Humidity(2)=NaN;a=add_microphone_rh_factors(p,cfg);b=calculate_b_abs(a,[-1 0;0 -1],3,6);assert(isnan(b(1)));assert(isfinite(b(2)));
fprintf('PASS: RH units/sign, calibration reference, invalid RH, phase preservation, unequal sample/BG humidity, resonance order, BG statistics, instrument restriction, duplicate protection.\n');
end
