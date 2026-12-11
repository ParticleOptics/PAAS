function [ppb, source] = resolve_no2_concentrations(cfg, n_steps)
%RESOLVE_NO2_CONCENTRATIONS Supplied NO2 mole fractions in ppb, before photolysis.
% Explicit NO2_conc_per_step_ppb takes precedence over optional flow metadata.
% Legacy entries use bottle_conc * NO2_flow / total_flow. total_flow may be
% scalar or per-step. No MFC gas conversion is added to explicit concentrations.
% Always return one column-vector value per NO2_periods interval.
validateattributes(n_steps,{'numeric'},{'scalar','integer','positive','finite'});
if isfield(cfg,'NO2_conc_per_step_ppb')
    ppb = checked_vector(cfg.NO2_conc_per_step_ppb,n_steps,'NO2_conc_per_step_ppb',false);
    source = 'NO2_conc_per_step_ppb';
    return
end
required = {'bottle_conc','NO2_flow','total_flow'};
if ~all(isfield(cfg,required))
    error('PAAS:MissingNO2Concentration', ...
        'Provide NO2_conc_per_step_ppb or bottle_conc, NO2_flow and total_flow.');
end
bottle = checked_vector(cfg.bottle_conc,1,'bottle_conc',true);
flow = checked_vector(cfg.NO2_flow,n_steps,'NO2_flow',false);
total = cfg.total_flow;
if isnumeric(total) && isscalar(total)
    total = checked_vector(total,1,'total_flow',true);
else
    total = checked_vector(total,n_steps,'total_flow',true);
end
if any(flow>total)
    error('PAAS:InvalidNO2Concentration','NO2_flow cannot exceed total_flow.');
end
ppb = (flow./total).*bottle;
source = 'legacy_flow_ratio';
end

function value = checked_vector(value,n,name,positive)
if ~isnumeric(value) || ~isreal(value) || ~isvector(value) || ...
        numel(value)~=n || any(~isfinite(value(:))) || ...
        any(value(:)<0) || (positive && any(value(:)<=0))
    error('PAAS:InvalidNO2Concentration', ...
        '%s must contain %d finite, nonnegative numeric value(s); flows/stock must be positive where required.',name,n);
end
value=double(value(:));
end
