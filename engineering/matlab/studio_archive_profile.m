function studio_archive_profile(runFolder,profile)
%STUDIO_ARCHIVE_PROFILE Record requested, unqualified profile before final hash.
    if isempty(fieldnames(profile)), return; end
    check="not_applicable";
    if isfield(profile,'RapidAcceleratorUpToDateCheck'), check=profile.RapidAcceleratorUpToDateCheck; end
    metadata=struct('schema_version',1,'mode',profile.SimulationMode, ...
        'fast_restart',profile.FastRestart,'rapid_up_to_date_check',check,'qualified',false);
    fid=fopen(fullfile(runFolder,'execution_profile.json'),'w','n','UTF-8');
    assert(fid>=0,'Engineering:Campaign:ProfileArchive','Cannot archive execution profile.');
    cleanup=onCleanup(@() fclose(fid)); %#ok<NASGU>
    text=jsonencode(metadata);
    assert(fprintf(fid,'%s\n',text)==strlength(string(text))+1, ...
        'Engineering:Campaign:ProfileArchive','Cannot write execution profile.');
end
