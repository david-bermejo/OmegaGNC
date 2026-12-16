function studio_campaign_event(kind, data)
% Optional live telemetry. No effect during ordinary MATLAB runs.
    if isempty(getenv('ENGINEERING_STUDIO_CONTROL')), return; end
    data.kind = char(kind);
    data.version = 1;
    fprintf('STUDIO_PROGRESS:%s\n', jsonencode(data));
end
