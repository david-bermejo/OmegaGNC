function export_scenario_inspection(testID,folder,preflight)
    if nargin<3, preflight=false; end
%EXPORT_SCENARIO_INSPECTION Transient Studio report from the current specification.
% No dependency refresh, adapter execution, simulation or evidence generation.
    specFolder=fullfile(folder,'specification');
    mkdir(specFolder);
    export_requirements(specFolder);
    files=dir(fullfile(specFolder,'**','index.json'));
    assert(numel(files)==1,'Expected exactly one StrictDoc index.');
    db=import_requirements(fullfile(files(1).folder,files(1).name));
    test=db.tests(db.tests.test_id==string(testID),:);
    [report,cfg]=inspect_test_scenario(test);
    report.verification = scenario_verification_context(db,string(testID));
    if preflight, report.validation=validate_test_scenario(test,cfg); end
    file=fopen(fullfile(folder,'scenario.json'),'w','n','UTF-8');
    assert(file>=0,'Cannot write scenario inspection.');
    close_file=onCleanup(@() fclose(file)); %#ok<NASGU>
    fprintf(file,'%s',jsonencode(report));
end
