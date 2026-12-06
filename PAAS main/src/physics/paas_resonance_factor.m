function [factor,f0] = paas_resonance_factor(fref,Q,Tref,source_fraction,T,fop,target_fraction)
% Peak-equivalent amplitude, from an ordinary Lorentzian fitted to R^2.
% No RH correction, temperature offset, or absolute cell-constant transfer.
f0 = fref ./ paas_dry_sound_speed(Tref,source_fraction) .* ...
    paas_dry_sound_speed(T,target_fraction);
factor = sqrt(1 + (2.*Q.*(fop-f0)./f0).^2);
factor(~isfinite(fop) | fop<=0 | ~isfinite(f0) | f0<=0) = NaN;
end
