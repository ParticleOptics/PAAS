function p = fit_resonance_r2(file)
% Refit the saved measured R using an ordinary Lorentzian in R^2.
% Stored legacy fits to R are deliberately not reused.
if isstruct(file)
    s=file;
    file='in-memory measured scan';
else
    s=load(file,'frequency','R','mean_temperature');
end
f=s.frequency(:); r=s.R(:);
valid=isfinite(f)&isfinite(r);f=f(valid);r=r(valid);
if numel(f)<6 || numel(unique(f))<6 || max(r.^2)<=0 || ...
        ~isscalar(s.mean_temperature) || ~isfinite(s.mean_temperature)
    error('Invalid measured frequency scan: %s',file);
end
y=r.^2/max(r.^2);
[~,i]=max(y);span=max(f)-min(f);
% Bound f0 inside the scan, 2<Q<100; amplitude solved analytically.
model=@(v) 1./(1+(2*(2+98/(1+exp(-v(2))))*(f- ...
    (min(f)+span/(1+exp(-v(1)))))/(min(f)+span/(1+exp(-v(1))))).^2);
objective=@(v) sum((y-model(v)*(model(v)'*y)/(model(v)'*model(v))).^2);
x=min(.999,max(.001,(f(i)-min(f))/span));best=Inf;
for q0=[10 22 40]
    [v,loss]=fminsearch(objective,[log(x/(1-x)),log((q0-2)/(100-q0))], ...
        optimset('Display','off','TolX',1e-10,'TolFun',1e-12,'MaxFunEvals',4000));
    if loss<best, best=loss;vbest=v;end
end
v=vbest;p.f0=min(f)+span/(1+exp(-v(1)));p.Q=2+98/(1+exp(-v(2)));
h=model(v);p.amplitude=(h'*y)/(h'*h)*max(r.^2);
p.temperature_c=s.mean_temperature;p.source_file=file;
p.r2=1-best/sum((y-mean(y)).^2);
p.frequency=f;p.R=r;
if p.f0-p.f0/(2*p.Q)<min(f) || p.f0+p.f0/(2*p.Q)>max(f)
    warning('PAAS:IncompleteResonanceScan','Scan does not cover both half-maximum crossings: %s',file);
end
end
