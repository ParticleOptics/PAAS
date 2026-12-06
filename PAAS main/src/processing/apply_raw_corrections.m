function paas = apply_raw_corrections(paas, cfg)
%APPLY_RAW_CORRECTIONS Apply campaign-specific corrections to raw data:
%   - phase angle rotation
%   - correction of cell constant
%   - wavelength- and period-specific signal scaling
%   - mark interlock failure periods as NaN
% Resonance factors are assigned separately in run_campaign and applied
% after background subtraction in calculate_b_abs.

    arguments
        paas table
        cfg struct
    end

    % -------------------------------------------------------------
    % Phase angle correction
    % -------------------------------------------------------------
    if isfield(cfg,"phase_angle_soll") && ...
       isfield(cfg,"phase_angle_soll_period") && ...
       isfield(cfg,"phase_angle_soll_lasers")
    
        % --- Time selection ---
        period = datetime(cfg.phase_angle_soll_period, ...
                          "TimeZone", paas.TimeStamp.TimeZone);
    
        idx_time = paas.TimeStamp >= period(1) & ...
                   paas.TimeStamp <  period(2);
    
        % --- Laser selection ---
        idx_laser = ismember(paas.Laser, cfg.phase_angle_soll_lasers);
    
        % --- Combined mask ---
        idx = idx_time & idx_laser;
    
        if any(idx)
            % Phase correction only for selected subset
            dphi = deg2rad(cfg.phase_angle_soll - paas.Lockin_Phasing(idx));
    
            X_new = paas.X(idx).*cos(dphi) - paas.Y(idx).*sin(dphi);
            Y_new = paas.X(idx).*sin(dphi) + paas.Y(idx).*cos(dphi);
    
            paas.X(idx) = X_new;
            paas.Y(idx) = Y_new;
    
            fprintf(['Phase angle set to %.1f° for lasers [%s] ' ...
                     'in period %s to %s (%d points).\n\n'], ...
                cfg.phase_angle_soll, ...
                num2str(cfg.phase_angle_soll_lasers), ...
                datestr(period(1)), ...
                datestr(period(2)), ...
                sum(idx));
        end
    end


    % -------------------------------------------------------------
    % Cell constant correction
    % -------------------------------------------------------------
    if isfield(cfg,"c_cell_soll") && isfield(cfg,"c_cell_soll_period")

        period = datetime(cfg.c_cell_soll_period, ...
                          "TimeZone", paas.TimeStamp.TimeZone);
    
        idx = paas.TimeStamp >= period(1) & paas.TimeStamp < period(2);
    
        if any(idx)
            
            Calbration_CellConstant_new = cfg.c_cell_soll;
            Calibration_Gain_new        = cfg.calibration_gain;
    
            paas.Calbration_CellConstant(idx) = Calbration_CellConstant_new;
            paas.Calibration_Gain(idx)        = Calibration_Gain_new;
    
            fprintf(['Cell constant set to %.4f and calibration gain to %.1f ' ...
                     'for period %s to %s (%d timestamps).\n\n'], ...
                Calbration_CellConstant_new, ...
                Calibration_Gain_new, ...
                datestr(period(1)), ...
                datestr(period(2)), ...
                sum(idx));
        end
    end

    % Apply wavelength- and period-specific cell-constant overrides after
    % the instrument default. This permits a configuration change for one
    % wavelength without changing the common cell constant for other lasers.
    if isfield(cfg,"c_cell_soll_overrides") && ...
       ~isempty(cfg.c_cell_soll_overrides)

        overrides = cfg.c_cell_soll_overrides;

        for i = 1:numel(overrides)
            override = overrides(i);

            if ~isfield(override,"wavelength_nm") || ...
               ~isfield(override,"cell_constant") || ...
               ~isfield(override,"period")
                warning(['Skipping c_cell_soll_overrides entry %d: ' ...
                         'wavelength_nm, cell_constant and period are required.'], i)
                continue
            end

            override_period = datetime(override.period, ...
                                       "TimeZone", paas.TimeStamp.TimeZone);
            wavelength_tolerance_nm = 1;
            idx_override = ...
                paas.TimeStamp >= override_period(1) & ...
                paas.TimeStamp <  override_period(2) & ...
                abs(paas.Laser_WaveLength - override.wavelength_nm) < ...
                    wavelength_tolerance_nm;

            if any(idx_override)
                paas.Calbration_CellConstant(idx_override) = ...
                    override.cell_constant;

                fprintf(['Cell constant overridden to %.4f at %.0f nm ' ...
                         'for period %s to %s (%d timestamps).\n\n'], ...
                    override.cell_constant, ...
                    override.wavelength_nm, ...
                    datestr(override_period(1)), ...
                    datestr(override_period(2)), ...
                    sum(idx_override));
            end
        end
    end

    % -------------------------------------------------------------
    % Powermeter attenuation correction (wavelength-based)
    % -------------------------------------------------------------
    if isfield(cfg,"Powermeter_Attenuation_soll_wl") && ...
       ~isempty(cfg.Powermeter_Attenuation_soll_wl)

        % A period remains supported for exceptional campaign-specific
        % overrides. Without one, the instrument-level attenuation applies
        % to the complete dataset.
        has_attenuation_period = ...
            isfield(cfg,"Powermeter_Attenuation_period") && ...
            ~isempty(cfg.Powermeter_Attenuation_period);

        if has_attenuation_period
            period = datetime(cfg.Powermeter_Attenuation_period, ...
                              "TimeZone", paas.TimeStamp.TimeZone);

            idx_time = paas.TimeStamp >= period(1) & ...
                       paas.TimeStamp <  period(2);
        else
            idx_time = true(height(paas), 1);
        end
    
        if any(idx_time)
    
            wl_map = cfg.Powermeter_Attenuation_soll_wl;
    
            % Default: no correction
            scale = ones(sum(idx_time),1);
            
            wl_data = paas.Laser_WaveLength(idx_time);
            
            tol = 1;  % nm
            
            wl_fields = fieldnames(wl_map);
            
            for i = 1:numel(wl_fields)
            
                wl_key = wl_fields{i};
                wl_target = str2double(regexprep(wl_key, '[^0-9.]', ''));
            
                mask = abs(wl_data - wl_target) < tol;
            
                if any(mask)
            
                    A_soll = wl_map.(wl_key);
                    A_meas = paas.Powermeter_Attenuation(idx_time);
                    A_meas = A_meas(mask);
            
                    A_soll_lin = 10^(A_soll/10);
                    A_meas_lin = 10.^(A_meas/10);
            
                    scale(mask) = A_soll_lin ./ A_meas_lin;
            
                end
            end
            
            % Apply correction
            paas.Power(idx_time) = paas.Power(idx_time) .* scale;
    
            if has_attenuation_period
                fprintf(['Powermeter attenuation corrected ' ...
                         '(wavelength-based) for period %s to %s ' ...
                         '(%d points).\n\n'], ...
                    datestr(period(1)), ...
                    datestr(period(2)), ...
                    sum(idx_time));
            else
                fprintf(['Powermeter attenuation corrected ' ...
                         '(wavelength-based) for all timestamps ' ...
                         '(%d points).\n\n'], ...
                    sum(idx_time));
            end
    
        end
    end

    % -------------------------------------------------------------
    % Dated powermeter attenuation overrides
    % -------------------------------------------------------------
    % Overrides refine the instrument-level wavelength attenuation for a
    % documented configuration period. The value is an effective attenuation:
    % it may include an optical-path normalization such as a window correction.
    if isfield(cfg,"Powermeter_Attenuation_soll_overrides") && ...
       ~isempty(cfg.Powermeter_Attenuation_soll_overrides)

        overrides = cfg.Powermeter_Attenuation_soll_overrides;
        wl_map = cfg.Powermeter_Attenuation_soll_wl;
        wl_fields = fieldnames(wl_map);

        for i = 1:numel(overrides)
            override = overrides(i);
            period = datetime(override.period, ...
                              "TimeZone", paas.TimeStamp.TimeZone);
            wl_target = double(override.wavelength_nm);
            A_override = double(override.attenuation_dB);

            idx = paas.TimeStamp >= period(1) & ...
                  paas.TimeStamp <  period(2) & ...
                  abs(paas.Laser_WaveLength - wl_target) < 1;

            if ~any(idx)
                continue
            end

            A_base = NaN;
            for j = 1:numel(wl_fields)
                field_wavelength = str2double(regexprep( ...
                    wl_fields{j}, '[^0-9.]', ''));
                if abs(field_wavelength - wl_target) < 1
                    A_base = wl_map.(wl_fields{j});
                    break
                end
            end

            if isnan(A_base)
                error(['No instrument-level powermeter attenuation found ' ...
                       'for override wavelength %.1f nm.'], wl_target)
            end

            scale_override = 10^((A_override - A_base)/10);
            paas.Power(idx) = paas.Power(idx) .* scale_override;

            fprintf(['Powermeter attenuation override %.4f dB applied ' ...
                     'at %.0f nm for period %s to %s (%d points).\n\n'], ...
                A_override, wl_target, datestr(period(1)), ...
                datestr(period(2)), sum(idx));
        end
    end

    % -------------------------------------------------------------
    % Generic signal correction
    % -------------------------------------------------------------
    % Each configured entry applies a dimensionless multiplicative factor
    % to all three lock-in signal representations. This keeps X, Y and R
    % mutually consistent without changing laser power, attenuation or the
    % cell constant. Resonance-response factors are handled separately.

    if isfield(cfg,"signal_corrections") && ...
       ~isempty(cfg.signal_corrections)

        corrections = cfg.signal_corrections;

        if ~ismember('Signal_Correction_Factor', ...
                     paas.Properties.VariableNames)
            paas.Signal_Correction_Factor = ones(height(paas), 1);
        end

        for i = 1:numel(corrections)
            correction = corrections(i);

            if ~isfield(correction,"wavelength_nm") || ...
               ~isfield(correction,"factor") || ...
               ~isfield(correction,"period")
                warning(['Skipping signal_corrections entry %d: ' ...
                         'wavelength_nm, factor and period are required.'], i)
                continue
            end

            factor = double(correction.factor);
            if ~isscalar(factor) || ~isfinite(factor) || factor <= 0
                error(['signal_corrections entry %d has an invalid ' ...
                       'factor. The factor must be a finite positive scalar.'], i)
            end

            correction_period = datetime(correction.period, ...
                                         "TimeZone", paas.TimeStamp.TimeZone);
            wavelength_nm = double(correction.wavelength_nm);
            idx = paas.TimeStamp >= correction_period(1) & ...
                  paas.TimeStamp <  correction_period(2) & ...
                  abs(paas.Laser_WaveLength - wavelength_nm) < 1;

            if ~any(idx)
                continue
            end

            paas.X(idx) = paas.X(idx) .* factor;
            paas.Y(idx) = paas.Y(idx) .* factor;
            paas.R(idx) = paas.R(idx) .* factor;
            paas.Signal_Correction_Factor(idx) = ...
                paas.Signal_Correction_Factor(idx) .* factor;

            fprintf(['Signal correction factor %.6f applied at %.0f nm ' ...
                     'for period %s to %s (%d timestamps).\n\n'], ...
                factor, wavelength_nm, datestr(correction_period(1)), ...
                datestr(correction_period(2)), sum(idx));
        end
    end

    % -------------------------------------------------------------
    % Minimum laser-power quality control
    % -------------------------------------------------------------
    % Determine a high-state reference power independently for every laser.
    % The configurable percentile is robust to long low-power periods that
    % could otherwise become the campaign median. Setting affected rows to
    % NaN prevents division by low power from producing absorption artefacts.
    if isfield(cfg,"minimum_laser_power_fraction") && ...
       ~isempty(cfg.minimum_laser_power_fraction)

        % Retain the corrected, unfiltered values for diagnostics. The
        % working Power column is still masked below and is the only one
        % used in the absorption calculation.
        paas.Power_before_quality_filter = paas.Power;

        minimum_fraction = double(cfg.minimum_laser_power_fraction);
        if ~isscalar(minimum_fraction) || ~isfinite(minimum_fraction) || ...
           minimum_fraction <= 0 || minimum_fraction > 1
            error(['minimum_laser_power_fraction must be a finite scalar ' ...
                   'greater than 0 and no greater than 1.'])
        end

        reference_percentile = 90;
        if isfield(cfg,"laser_power_reference_percentile") && ...
           ~isempty(cfg.laser_power_reference_percentile)
            reference_percentile = ...
                double(cfg.laser_power_reference_percentile);
        end
        if ~isscalar(reference_percentile) || ...
           ~isfinite(reference_percentile) || ...
           reference_percentile <= 0 || reference_percentile > 100
            error(['laser_power_reference_percentile must be a finite ' ...
                   'scalar greater than 0 and no greater than 100.'])
        end

        laser_ids = unique(paas.Laser);
        for i = 1:numel(laser_ids)
            idx_laser = paas.Laser == laser_ids(i);
            valid_power = idx_laser & isfinite(paas.Power) & paas.Power > 0;
            if ~any(valid_power)
                warning('No positive laser-power values for laser %g.', ...
                    laser_ids(i))
                continue
            end

            reference_power = prctile( ...
                paas.Power(valid_power), reference_percentile);
            minimum_power = minimum_fraction * reference_power;
            idx_low = idx_laser & isfinite(paas.Power) & ...
                paas.Power < minimum_power;
            paas.Power(idx_low) = NaN;

            wavelength = median(double( ...
                paas.Laser_WaveLength(idx_laser)), 'omitnan');
            fprintf(['Laser-power filter at %.0f nm: P%.0f reference ' ...
                     '%.3f mW, ' ...
                     'minimum %.3f mW (%.0f%%); %d rows masked.\n'], ...
                wavelength, reference_percentile, 1000*reference_power, ...
                1000*minimum_power, 100*minimum_fraction, sum(idx_low));
        end
        fprintf('\n')
    end

    % -------------------------------------------------------------
    % Interlock failure
    %   - Sets paas.Power = NaN for affected laser + time periods
    % -------------------------------------------------------------
    if ~isfield(cfg,"interlock_failure_period") || ...
       ~isfield(cfg,"interlock_failure_laser")
        return
    end

    periods = cfg.interlock_failure_period;
    lasers  = cfg.interlock_failure_laser;

    for i = 1:size(periods,1)

        % --- Time selection ---
        period = datetime(periods{i,:}, ...
                          "TimeZone", paas.TimeStamp.TimeZone);

        idx_time = paas.TimeStamp >= period(1) & ...
                   paas.TimeStamp <= period(2);

        % --- Laser selection ---
        laser_id = lasers(i);
        idx_laser = paas.Laser == laser_id;

        % --- Combined mask ---
        idx = idx_time & idx_laser;

        if any(idx)
            % Apply masking
            paas.Power(idx) = NaN;

            fprintf(['Interlock filter: Laser %d masked for period %s to %s ' ...
                     '(%d points).\n'], ...
                laser_id, ...
                datestr(period(1)), ...
                datestr(period(2)), ...
                sum(idx));
        end
    end

end
