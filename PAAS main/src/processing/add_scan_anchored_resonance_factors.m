function paas = add_scan_anchored_resonance_factors(paas,cfg)
if ~isfield(cfg,'instrument_id') || ~strcmp(cfg.instrument_id,'PAAS_4L_02_005')
    error('PAAS:UnsupportedInstrument','Scan-anchored correction is enabled only for PAAS-4L-02-005.');
end
c = cfg.resonance_corrections;
if numel(c)~=1, error('Exactly one scan-anchor configuration is required.'); end
if ismember('Resonance_Correction_Factor',paas.Properties.VariableNames)
    error('Resonance response factors have already been assigned.');
end
file = fullfile(cfg.frequency_scan_results_folder,c.anchor_file);
a = readtable(file,'TextType','string');
required = {'scan_time','source_file','scan_id','wavelength_nm','carrier_n2_fraction','temperature_c','f0_hz','Q'};
if ~all(ismember(required,a.Properties.VariableNames)) || height(a)==0
    error('Invalid resonance anchor manifest: %s',file);
end
at = datetime(a.scan_time,'InputFormat','yyyy-MM-dd HH:mm:ss','TimeZone',paas.TimeStamp.TimeZone);
vals = [a.carrier_n2_fraction a.temperature_c a.f0_hz a.Q];
if any(~isfinite(vals),'all') || any(isnat(at)) || any(diff(at)<=seconds(0)) || ...
    any(a.f0_hz<=0 | a.Q<=0 | a.temperature_c<=-273.15 | a.carrier_n2_fraction<0 | a.carrier_n2_fraction>1)
    error('Invalid or unordered resonance anchors.');
end
n=height(paas);
paas.Resonance_Correction_Factor=ones(n,1);
paas.Resonance_Frequency_Hz=nan(n,1);
paas.Resonance_Quality_Factor=nan(n,1);
paas.Resonance_Correction_Assigned=false(n,1);
paas.Resonance_Anchor_Index=zeros(n,1);
period=datetime(c.period,'TimeZone',paas.TimeStamp.TimeZone);
selected=paas.TimeStamp>=period(1) & paas.TimeStamp<period(2) & ismember(paas.Laser_WaveLength,c.wavelengths_nm);
t=paas.TimeStamp(selected);
% Previous scan, never interpolation. Before the first scan use that scan.
idx=ones(size(t));
for j=1:height(a), idx(t>=at(j))=j; end
% New-window interval uses the first retained future new-window scan.
if isfield(c,'window_change') && ~isempty(c.window_change)
    change=datetime(c.window_change,'TimeZone',paas.TimeStamp.TimeZone);
    future=find(at>=change,1);
    if isempty(future), error('No retained scan after the window change.'); end
    idx(t>=change & t<at(future))=future;
end
[factor,f0]=paas_resonance_factor(a.f0_hz(idx),a.Q(idx),a.temperature_c(idx), ...
    a.carrier_n2_fraction(idx),paas.Temperature(selected),paas.Laser_Frequency(selected),0);
paas.Resonance_Correction_Factor(selected)=factor;
paas.Resonance_Frequency_Hz(selected)=f0;
paas.Resonance_Quality_Factor(selected)=a.Q(idx);
paas.Resonance_Correction_Assigned(selected)=true;
paas.Resonance_Anchor_Index(selected)=idx;
if any(~isfinite(factor)), warning('PAAS:MissingResonanceInput','Invalid temperature/frequency; correction is NaN for %d records.',sum(~isfinite(factor))); end
fprintf('Scan-anchored correction: %d records, %d retained scans; temperature only.\n',sum(selected),height(a));
end
