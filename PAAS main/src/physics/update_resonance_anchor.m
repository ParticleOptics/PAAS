function status = update_resonance_anchor(file,row,replace_existing)
% Write one reviewed PAAS-4L-02-005 anchor, preserving other accepted scans.
% row must have the same eight columns as resonance_anchors.csv.
if nargin<3, replace_existing=false; end
names={'scan_time','source_file','scan_id','wavelength_nm', ...
    'carrier_n2_fraction','temperature_c','f0_hz','Q'};
if ~istable(row) || height(row)~=1 || ~isequal(row.Properties.VariableNames,names)
    error('PAAS:InvalidAnchor','Expected one anchor row with the required columns.');
end
row.scan_time=string(row.scan_time);row.source_file=string(row.source_file);
if isfile(file)
    old=readtable(file,'TextType','string');
    if ~isequal(old.Properties.VariableNames,names)
        error('PAAS:InvalidAnchor','Existing anchor table has an unexpected schema.');
    end
    old.scan_time=string(old.scan_time);old.source_file=string(old.source_file);
else
    old=row([],:);
end
match=old.source_file==row.source_file & old.scan_id==row.scan_id;
if sum(match)>1, error('PAAS:DuplicateAnchor','Multiple entries have the same source and scan ID.'); end
if any(match) && ~replace_existing
    status='exists';return
end
next=[old(~match,:);row];
t=datetime(next.scan_time,'InputFormat','yyyy-MM-dd HH:mm:ss');
v=next{:,3:end};
if any(isnat(t)) || any(~isfinite(v),'all') || ...
        any(next.carrier_n2_fraction<0 | next.carrier_n2_fraction>1) || ...
        any(next.temperature_c<=-273.15 | next.f0_hz<=0 | next.Q<=0) || ...
        any(next.scan_id<1 | mod(next.scan_id,1)~=0 | next.wavelength_nm<=0)
    error('PAAS:InvalidAnchor','Invalid anchor values; the file was not changed.');
end
[t,order]=sort(t);next=next(order,:);
if any(diff(t)<=seconds(0))
    error('PAAS:DuplicateAnchorTime','Two anchors have the same time; the file was not changed.');
end
folder=fileparts(file);if isempty(folder),folder=pwd;end
if ~isfolder(folder),mkdir(folder);end
tmp=[tempname(folder) '.csv'];
cleanup=onCleanup(@()remove_temp(tmp));
writetable(next,tmp);
if isfile(file)
    backup=fullfile(folder,'anchor_backups');if ~isfolder(backup),mkdir(backup);end
    [~,unique]=fileparts(tempname(backup));
    copyfile(file,fullfile(backup,['resonance_anchors_' datestr(now,'yyyymmdd_HHMMSS') '_' unique '.csv']));
end
movefile(tmp,file,'f');
if any(match),status='replaced';else,status='added';end
end

function remove_temp(file)
if isfile(file),delete(file);end
end
