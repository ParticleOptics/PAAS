function c = paas_dry_sound_speed(Tc, bottle_fraction)
% Dry N2/synthetic-air ideal gas model. T is downstream temperature in C.
% bottle_fraction=1: N2; =0: 79/21 molar N2/O2 synthetic air.
R = 8.31446261815324;
t = (Tc + 273.15)/1000;
cpN = 28.98641 + 1.853978*t - 9.647459*t.^2 + 16.63537*t.^3 + .000117./t.^2;
cpO = 31.32234 - 20.23531*t + 57.86644*t.^2 - 36.50624*t.^3 - .007374./t.^2;
o = .21*(1-bottle_fraction);
cp = (1-o).*cpN + o.*cpO;
M = (1-o)*.0280134 + o*.0319988;
c = sqrt(cp./(cp-R).*R.*(Tc+273.15)./M);
c(~isfinite(Tc) | Tc<=-273.15) = NaN;
end
