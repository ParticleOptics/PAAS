function test_update_resonance_anchor
addpath(fullfile(fileparts(fileparts(mfilename('fullpath'))),'src','physics'));
folder=tempname;mkdir(folder);cleanup=onCleanup(@()rmdir(folder,'s'));
file=fullfile(folder,'anchors.csv');if isfile(file),delete(file);end
names={'scan_time','source_file','scan_id','wavelength_nm','carrier_n2_fraction','temperature_c','f0_hz','Q'};
a=table("2026-11-17 09:00:00","paas_005_scan_261117.csv",1,405,1,25,3273,22,'VariableNames',names);
assert(strcmp(update_resonance_anchor(file,a),'added'));
b=a;b.scan_time="2026-11-01 09:00:00";b.source_file="paas_005_scan_261101.csv";
assert(strcmp(update_resonance_anchor(file,b),'added'));
t=readtable(file,'TextType','string');assert(height(t)==2 && t.scan_time(1)==b.scan_time);
a.Q=23;before=fileread(file);assert(strcmp(update_resonance_anchor(file,a),'exists'));assert(strcmp(fileread(file),before));
assert(strcmp(update_resonance_anchor(file,a,true),'replaced'));t=readtable(file,'TextType','string');assert(t.Q(2)==23 && t.Q(1)==22);
c=a;c.source_file="different.csv";before=fileread(file);
try,update_resonance_anchor(file,c);error('Test:Failure','Expected collision error');catch e,assert(strcmp(e.identifier,'PAAS:DuplicateAnchorTime'));end
assert(strcmp(before,fileread(file)));
c.scan_time="2026-12-01 09:00:00";c.carrier_n2_fraction=1.1;
try,update_resonance_anchor(file,c);error('Test:Failure','Expected fraction error');catch e,assert(strcmp(e.identifier,'PAAS:InvalidAnchor'));end
assert(strcmp(before,fileread(file)));assert(~isempty(dir(fullfile(folder,'anchor_backups','*.csv'))));
fprintf('PASS append, chronological order, duplicate keep, replacement, collision rejection, invalid gas rejection, backups.\n');

end
