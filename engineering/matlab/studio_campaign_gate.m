function studio_campaign_gate()
% Cooperatively pause only at a safe execution boundary. A stale UI lease
% releases the pause rather than leaving an unattended MATLAB process stuck.
    folder = getenv('ENGINEERING_STUDIO_CONTROL');
    if isempty(folder), return; end
    marker = fullfile(folder, 'pause.request');
    if ~live_request(marker), return; end
    original = pause('query');
    restore = onCleanup(@() pause(original)); %#ok<NASGU>
    pause('on');
    studio_campaign_event('paused', struct());
    while live_request(marker)
        pause(0.2);
    end
    studio_campaign_event('resumed', struct());
end

function yes = live_request(marker)
    yes = false;
    if ~isfile(marker), return; end
    try
        stamp = str2double(strtrim(fileread(marker)));
        age = posixtime(datetime('now','TimeZone','UTC')) - stamp;
        yes = isfinite(age) && age >= -5 && age < 30;
    catch
        % Resume if the controller disappeared or the lease cannot be read.
    end
end
