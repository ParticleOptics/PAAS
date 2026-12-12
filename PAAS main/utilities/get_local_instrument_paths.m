function paths = get_local_instrument_paths(inst, fields, config_file)
%GET_LOCAL_INSTRUMENT_PATHS Read machine-local folders for one PAAS instrument.
% Accept hyphenated or MATLAB-normalised instrument IDs. Relative folders are
% relative to local_config.json; ~ means the current user's home directory.
% No machine layout is assumed, and this helper does not create directories.
if nargin<3
    root=fileparts(fileparts(mfilename('fullpath')));
    config_file=fullfile(root,'config','local_config.json');
end
config_file=char(config_file);
if ~isfile(config_file)
    error('PAAS:MissingLocalConfig', ...
        'Missing %s. Copy local_config.example.json to local_config.json and enter your folders.',config_file);
end
inst=char(inst); key=matlab.lang.makeValidName(strrep(inst,'_','-'));
local=jsondecode(fileread(config_file));
if ~isfield(local,key)
    error('PAAS:MissingLocalInstrument','Add %s to %s.',strrep(inst,'_','-'),config_file);
end
fields=cellstr(string(fields)); paths=struct();
for i=1:numel(fields)
    field=fields{i};
    if ~isfield(local.(key),field)
        error('PAAS:MissingLocalPath','Set %s.%s in %s.',strrep(inst,'_','-'),field,config_file);
    end
    value=local.(key).(field);
    if ~(ischar(value)&&isrow(value)) && ~(isstring(value)&&isscalar(value))
        error('PAAS:InvalidLocalPath','%s.%s must be a nonempty path string.',inst,field);
    end
    value=char(value);
    if isempty(strtrim(value))
        error('PAAS:InvalidLocalPath','%s.%s must be a nonempty path string.',inst,field);
    end
    if strcmp(value,'~')
        value=char(java.lang.System.getProperty('user.home'));
    elseif startsWith(value,'~/') || startsWith(value,['~' char(92)])
        value=fullfile(char(java.lang.System.getProperty('user.home')),value(3:end));
    elseif startsWith(value,'~')
        error('PAAS:InvalidLocalPath','Use ~/ for your home folder or supply an absolute path.');
    elseif isempty(regexp(value,'^(/|[A-Za-z]:[\\/]|\\\\)','once'))
        value=fullfile(fileparts(config_file),value);
    end
    paths.(field)=value;
end
end
