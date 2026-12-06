function paas = add_microphone_rh_factors(paas, cfg)
%ADD_MICROPHONE_RH_FACTORS Assign manufacturer-based microphone RH factors.
% Raw X/Y/R remain unchanged. calculate_b_abs and compute_bg_statistics apply
% the factor before sample/background averaging and subtraction. No change to
% resonance, phase, STP, or aerosol evaporation corrections is made here.
% Missing configuration is a no-op. Enabled correction is restricted to 005.
if ~isfield(cfg,'microphone_rh_correction') || ...
        ~cfg.microphone_rh_correction.enabled
    return
end
if ~isfield(cfg,'instrument_id') || ...
        ~strcmp(strrep(char(cfg.instrument_id),'_','-'),'PAAS-4L-02-005')
    error('PAAS:MicrophoneRHInstrument','Microphone RH correction is configured only for PAAS-4L-02-005.');
end
if ismember('Microphone_RH_Factor',paas.Properties.VariableNames)
    error('PAAS:MicrophoneRHDuplicate','Microphone RH factors already assigned.');
end
if ~ismember('Humidity',paas.Properties.VariableNames)
    error('PAAS:MicrophoneRHMissing','Measured downstream Humidity is required.');
end
c=cfg.microphone_rh_correction;
if ~strcmp(c.rh_source,'downstream')
    error('PAAS:MicrophoneRHSource','Only measured downstream RH is supported.');
end
paas.Microphone_RH_Factor = microphone_rh_factor( ...
    paas.Humidity,c.coefficient_db_per_rh_percent,c.reference_rh_percent);
end
