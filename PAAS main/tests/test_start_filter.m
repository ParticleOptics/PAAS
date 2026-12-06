function test_start_filter
root=fileparts(fileparts(mfilename('fullpath')));addpath(genpath(root));
% Both valve conventions are used by campaign configurations.
for valves={[-1 0;0 -1],[0 -1;-1 0]}
    v=valves{1};states=[v(2,:);0 0;v(2,:);v(1,:);v(2,:);0 0;0 0;v(2,:);v(1,:);v(2,:);0 0;v(2,:)];
    p=table((1:12)',states(:,1),states(:,2),'VariableNames',{'ID','Relay1','Relay2'});
    a=remove_start_segments(p,v);assert(isequal(a.ID,[4;5;9;10]));
    a=remove_start_segments(p(1:3,:),v);assert(isempty(a));
    a=remove_start_segments(p([],:),v);assert(isempty(a));
    a=remove_start_segments(p(4:5,:),v);assert(isequal(a.ID,[4;5]));
end
fprintf('PASS: initial sample removal, zero-relay restarts, repeated flags, first BG retained, no later BG, empty input, both valve conventions.\n');
end
