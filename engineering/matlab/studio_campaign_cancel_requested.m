function yes = studio_campaign_cancel_requested()
%STUDIO_CAMPAIGN_CANCEL_REQUESTED Opt-in cancellation at safe boundaries.
% The control directory belongs to this invocation. Unlike pause, a cancel
% request is durable for the lifetime of the invocation and is irreversible.
    yes = false;
    folder = getenv('ENGINEERING_STUDIO_CONTROL');
    if isempty(folder) || ~strcmp(getenv('ENGINEERING_STUDIO_CANCEL_V1'),'1'), return; end
    marker = fullfile(folder,'cancel.request');
    if ~isfile(marker), return; end
    try
        yes = strcmp(strtrim(fileread(marker)), 'cancel-v1');
    catch
        % A transient file access failure is retried at the next boundary.
    end
end
