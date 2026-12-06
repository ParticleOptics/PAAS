function factor = microphone_rh_factor(rh, coefficient, reference_rh)
%MICROPHONE_RH_FACTOR Voltage sensitivity normalisation to calibration RH.
% RH and reference are percentages (20 means 20% RH). Manufacturer coefficient
% is dB per percentage point RH. Positive coefficient means increasing
% microphone sensitivity with RH. Divide by the relative amplitude gain.
% Invalid RH remains missing; do not clamp or silently assume dry air.
validateattributes(coefficient,{'numeric'},{'scalar','real','finite','nonnegative'});
validateattributes(reference_rh,{'numeric'},{'scalar','real','finite','>=',0,'<',100});
factor = 10.^(-coefficient.*(rh-reference_rh)./20);
factor(~isfinite(rh) | rh<0 | rh>=100) = NaN;
end
