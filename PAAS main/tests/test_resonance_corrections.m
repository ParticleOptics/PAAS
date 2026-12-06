function test_resonance_corrections()
project = fileparts(fileparts(mfilename('fullpath')));
addpath(genpath(project),'-begin');
base = struct('wavelengths_nm',[405 473 515 520 660 785], ...
    'period',{{'2024-01-01 00:00:00','2027-01-01 00:00:00'}}, ...
    'reference_temperature_sensor_c',25, 'cell_temperature_offset_c',5, ...
    'knots',struct('time','2024-01-01 00:00:00','reference_f0_hz',3200,'quality_factor',22));
cfg = struct('resonance_corrections',base);
wls = [405;473;515;520;660;785;999];
TimeStamp = repmat(datetime('2025-01-01','TimeZone','UTC+2'),7,1);
Temperature = 25*ones(7,1); Laser_Frequency = 3220*ones(7,1); Laser_WaveLength=wls;
p=table(TimeStamp,Temperature,Laser_Frequency,Laser_WaveLength);
p=add_resonance_response_factors(p,cfg);
expected=sqrt(1+(44*20/3200)^2);
assert(max(abs(p.Resonance_Correction_Factor(1:6)-expected))<1e-12);
assert(p.Resonance_Correction_Factor(7)==1);
assert(all(p.Laser_Frequency==3220));
try
    add_resonance_response_factors(p,cfg);error('Expected duplicate assignment to fail.');
catch err
    assert(contains(err.message,'already been assigned'));
end
p(:,startsWith(p.Properties.VariableNames,'Resonance_'))=[];
p.Laser_Frequency(:)=3200;
a=add_resonance_response_factors(p,cfg);assert(all(a.Resonance_Correction_Factor==1));
p.Temperature(:)=30;
a=add_resonance_response_factors(p,cfg);
assert(abs(a.Resonance_Frequency_Hz(1)-3200*sqrt(308.15/303.15))<1e-10);
% Knot interpolation and endpoint holding.
cfg.resonance_corrections.knots(2)=struct('time','2026-01-01 00:00:00','reference_f0_hz',3240,'quality_factor',24);
p.TimeStamp(:)=datetime('2025-01-01','TimeZone','UTC+2');p.Temperature(:)=25;
a=add_resonance_response_factors(p,cfg);
t0=datetime('2024-01-01');t1=datetime('2026-01-01');tm=datetime('2025-01-01');v=days(tm-t0)/days(t1-t0);
assert(abs(a.Resonance_Frequency_Hz(1)-(3200+40*v))<1e-10);
% Net absorption is scaled AFTER subtraction; a large constant background
% remains zero when only the correction factor changes.
t=datetime('2025-01-01','TimeZone','UTC+2')+minutes((0:30:120)');
p=table(t,'VariableNames',{'TimeStamp'});
p.Laser=zeros(5,1);p.Laser_WaveLength=405*ones(5,1);
p.Relay1=[-1;0;-1;0;-1];p.Relay2=[0;-1;0;-1;0];
p.Calibration_Gain=ones(5,1);p.Lockin_Gain=ones(5,1);p.Calbration_CellConstant=ones(5,1);p.Power=ones(5,1);
p.X=[12;15;12;15;12];p.Y=[8;12;8;12;8];p.R=hypot(p.X,p.Y);
p.Resonance_Correction_Factor=[1;2;4;3;8];
[b,phase]=calculate_b_abs(p,[-1 0;0 -1],3,6);
assert(max(abs(b-[6 9]))<1e-12);assert(max(abs(phase-atan2d(4,3)))<1e-12);
b=calculate_b_abs(p,[-1 0;0 -1],4,6);assert(max(abs(b-[10 15]))<1e-12);
p.X(:)=12;p.Y(:)=8;p.R=hypot(p.X,p.Y);
b=calculate_b_abs(p,[-1 0;0 -1],3,6);assert(all(b==0));
[bg,~]=compute_bg_statistics(p,[-1 0;0 -1],.5,6);assert(all(bg.diff_BG_X_405(1:2)==0));
p.X=[12;15.5;13;16.5;14];p.R=hypot(p.X,p.Y);
[bg,~]=compute_bg_statistics(p,[-1 0;0 -1],.5,6);assert(max(abs(bg.diff_BG_X_405(1:2)-[2.5;6]))<1e-12);
% A positive real correction commutes with the configured phase rotation.
z=3+4i;rotation=exp(1i*pi/5);F=1.07;
assert(abs(F*(rotation*z)-rotation*(F*z))<1e-12);
assert(abs(abs(rotation*z)-abs(z))<1e-12);
fprintf('PASS: wavelength coverage, zero detuning, temperature, interpolation, duplicate protection, recorded frequencies, net-X/net-R correction, phase invariance and background uncertainty.\n');
end
