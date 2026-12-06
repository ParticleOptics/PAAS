function paas = add_resonance_response_factors(paas, cfg)
%ADD_RESONANCE_RESPONSE_FACTORS Assign acoustic amplitude correction factors.
% Called separately by run_campaign after raw corrections. X, Y and R are
% unchanged here. calculate_b_abs applies the sample-block mean factor after
% background subtraction; compute_bg_statistics scales background differences.
% The scan_anchored_temperature mode uses accepted scans, downstream
% temperature and recorded modulation frequency for PAAS-4L-02-005.
% The legacy mode interpolates configured resonance/Q knots and retains its
% existing temperature-offset convention. With no configuration, return unchanged.

    if ~isfield(cfg, 'resonance_corrections') || isempty(cfg.resonance_corrections)
        return
    end
    if isfield(cfg.resonance_corrections,'mode') && ...
            strcmp(cfg.resonance_corrections(1).mode,'scan_anchored_temperature')
        paas = add_scan_anchored_resonance_factors(paas,cfg);
        return
    end
    if ismember('Resonance_Correction_Factor', paas.Properties.VariableNames)
        error('Resonance response factors have already been assigned.');
    end
    required = {'Temperature','Laser_Frequency','Laser_WaveLength','TimeStamp'};
    if ~all(ismember(required, paas.Properties.VariableNames))
        error('Resonance correction requires temperature, wavelength, frequency and time.');
    end
    n = height(paas);
    paas.Resonance_Correction_Factor = ones(n,1);
    paas.Resonance_Frequency_Hz = NaN(n,1);
    paas.Resonance_Quality_Factor = NaN(n,1);
    paas.Resonance_Correction_Assigned = false(n,1);
    for k = 1:numel(cfg.resonance_corrections)
        c = cfg.resonance_corrections(k);
        period = datetime(c.period, 'TimeZone', paas.TimeStamp.TimeZone);
        if numel(period) ~= 2 || period(2) <= period(1)
            error('Invalid resonance correction period.');
        end
        selected = paas.TimeStamp >= period(1) & paas.TimeStamp < period(2) & ...
            ismember(paas.Laser_WaveLength, c.wavelengths_nm);
        if any(paas.Resonance_Correction_Assigned(selected))
            error('Overlapping resonance corrections are not permitted.');
        end
        if ~any(selected)
            continue
        end
        knots = c.knots;
        knot_time = datetime({knots.time}, 'TimeZone', paas.TimeStamp.TimeZone);
        knot_t = posixtime(knot_time(:));
        fref = [knots.reference_f0_hz]';
        q = [knots.quality_factor]';
        if any(~isfinite(fref) | fref <= 0 | ~isfinite(q) | q <= 0) || ...
                any(diff(knot_t) <= 0)
            error('Resonance knots must be finite, positive and chronologically ordered.');
        end
        t = posixtime(paas.TimeStamp(selected));
        if isscalar(knots)
            fref = repmat(fref, sum(selected), 1);
            q = repmat(q, sum(selected), 1);
        else
            t = min(max(t, knot_t(1)), knot_t(end));
            fref = interp1(knot_t, fref, t, 'linear');
            q = interp1(knot_t, q, t, 'linear');
        end
        Tref = 273.15 + c.reference_temperature_sensor_c + c.cell_temperature_offset_c;
        if ~isscalar(Tref) || ~isfinite(Tref) || Tref <= 0
            error('Invalid reference cell temperature.');
        end
        Tcell = 273.15 + paas.Temperature(selected) + c.cell_temperature_offset_c;
        fop = paas.Laser_Frequency(selected);
        valid = isfinite(Tcell) & Tcell > 0 & isfinite(fop) & fop > 0;
        f0 = NaN(size(Tcell));
        factor = NaN(size(Tcell));
        f0(valid) = fref(valid) .* sqrt(Tcell(valid)/Tref);
        delta = 2*q(valid).*(fop(valid)-f0(valid))./f0(valid);
        factor(valid) = sqrt(1 + delta.^2);
        paas.Resonance_Correction_Factor(selected) = factor;
        paas.Resonance_Frequency_Hz(selected) = f0;
        paas.Resonance_Quality_Factor(selected) = q;
        paas.Resonance_Correction_Assigned(selected) = true;
        if any(~valid)
            warning('PAAS:MissingResonanceInput', ...
                '%d records lack valid temperature/frequency for resonance correction.',sum(~valid));
        end
        fprintf(['Resonance amplitude correction assigned to wavelengths [%s] nm: ' ...
            '%d records, median factor %.5f (applied after background subtraction).\n'], ...
            num2str(c.wavelengths_nm(:)'), sum(selected), median(factor,'omitnan'));
    end
end
