function test_local_instrument_paths
% Portable path resolution without changing the user's local config.
f=fullfile(tempname,'local_config.json');mkdir(fileparts(f));
cleanup=onCleanup(@()rmdir(fileparts(f),'s'));
L.PAAS_4L_02_004=struct('data','data with spaces','output',fullfile(tempdir,'cal-output'),'home','~/cal-data','windows','C:\measurements\004','unc','\\server\share');
L.PAAS_4L_02_005=struct('data','different-data');
write_config(f,L);
p=get_local_instrument_paths('PAAS-4L-02-004',{'data','output','home','windows','unc'},f);
assert(strcmp(p.data,fullfile(fileparts(f),'data with spaces')));
assert(strcmp(p.output,fullfile(tempdir,'cal-output')));
assert(strcmp(p.home,fullfile(char(java.lang.System.getProperty('user.home')),'cal-data')));
assert(strcmp(p.windows,L.PAAS_4L_02_004.windows));
assert(strcmp(p.unc,L.PAAS_4L_02_004.unc));
q=get_local_instrument_paths('PAAS_4L_02_004',{'data'},f);assert(strcmp(q.data,p.data));
q=get_local_instrument_paths('PAAS-4L-02-005',{'data'},f);assert(~strcmp(q.data,p.data));
expect_error(@()get_local_instrument_paths('PAAS-4L-02-004',{'absent'},f),'PAAS:MissingLocalPath');
expect_error(@()get_local_instrument_paths('PAAS-4L-02-999',{'data'},f),'PAAS:MissingLocalInstrument');
expect_error(@()get_local_instrument_paths('PAAS-4L-02-004',{'data'},[f '.missing']),'PAAS:MissingLocalConfig');
for value={42,'','   ','~other/data'}
 L.PAAS_4L_02_004.data=value{1};write_config(f,L);
 expect_error(@()get_local_instrument_paths('PAAS-4L-02-004',{'data'},f),'PAAS:InvalidLocalPath');
end
fprintf('PASS: instrument-specific local paths, relative/home/absolute paths, and actionable missing/invalid settings.\n');
end
function write_config(f,L)
fid=fopen(f,'w');assert(fid~=-1);fprintf(fid,'%s',jsonencode(L));fclose(fid);
end
function expect_error(f,id)
try,f();catch e,assert(strcmp(e.identifier,id),e.message);return,end
error('Expected %s.',id);
end
