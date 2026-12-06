function paas = remove_start_segments(paas, valve_functionality)
%REMOVE_START_SEGMENTS Require a valid background at startup and after (0,0).
% Discard all initial records before the first configured background state.
% Each (0,0) relay record restarts this exclusion, irrespective of campaign.
% Retain the first subsequent background record and normal records after it.
% If no subsequent background occurs, discard the rest of the data.

    is_zero = paas.Relay1 == 0 & paas.Relay2 == 0;
    is_bg = paas.Relay1 == valve_functionality(1,1) & ...
            paas.Relay2 == valve_functionality(1,2);
    keep = false(height(paas),1);
    waiting_for_background = true;
    for i = 1:height(paas)
        if is_zero(i)
            waiting_for_background = true;
        elseif is_bg(i)
            waiting_for_background = false;
        end
        keep(i) = ~waiting_for_background;
    end
    paas = paas(keep,:);
end
