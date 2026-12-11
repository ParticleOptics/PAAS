function test_no2_concentrations
% Explicit concentrations are authoritative; legacy entries remain supported.
c=struct('NO2_conc_per_step_ppb',[540 108 216]);
[p,source]=resolve_no2_concentrations(c,3);
assert(isequal(p,[540;108;216]) && strcmp(source,'NO2_conc_per_step_ppb'));
c.NO2_flow=[99 99 99];c.total_flow=0;c.bottle_conc=-1;
assert(isequal(resolve_no2_concentrations(c,3),p)); % Flow provenance is ignored.
c=struct('bottle_conc',540,'NO2_flow',[1.05 .21 .42],'total_flow',1.05);
legacy=resolve_no2_concentrations(c,3);
c.NO2_conc_per_step_ppb=legacy;
assert(isequal(resolve_no2_concentrations(c,3),legacy));
c=rmfield(c,'NO2_conc_per_step_ppb');c.total_flow=[1.05 1.5 .84];
assert(isequal(resolve_no2_concentrations(c,3),(c.NO2_flow(:)./c.total_flow(:))*540));
assert(resolve_no2_concentrations(struct('NO2_conc_per_step_ppb',0),1)==0);
for value={[],[1 2],[-1 1 2],[NaN 1 2],[Inf 1 2],{'1','2','3'},true(3,1),[1 2;3 4],[1+1i 2 3]}
    invalid=struct();invalid.NO2_conc_per_step_ppb=value{1};
    must_fail(@()resolve_no2_concentrations(invalid,3));
end
must_fail(@()resolve_no2_concentrations(struct(),2));
must_fail(@()resolve_no2_concentrations(struct('bottle_conc',540,'NO2_flow',1,'total_flow',0),1));
fprintf('PASS: explicit values, precedence, legacy and varying-flow fallback, invalid inputs.\n');
end
function must_fail(f)
try
    f();
catch err
    assert(startsWith(err.identifier,'PAAS:'));return
end
error('Expected concentration validation to fail.');
end
