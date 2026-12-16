function studio_campaign_phase(name)
% Optional phase telemetry, separate from the version-1 sample protocol.
    if isempty(getenv('ENGINEERING_STUDIO_CONTROL')), return; end
    fprintf('STUDIO_PHASE:%s\n',char(name));
end
