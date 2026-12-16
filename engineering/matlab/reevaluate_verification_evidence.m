function [results, comparison, previewFolder] = reevaluate_verification_evidence(runFolder, allowStatementReview)
%REEVALUATE_VERIFICATION_EVIDENCE Preview new acceptance criteria using stored metrics.
% Never executes a model/evaluator, edits original evidence or updates latest RVM.
% A preview is NOT a fresh verification campaign or formal compliance evidence.
    if nargin < 2, allowStatementReview = false; end
    assert(islogical(allowStatementReview) && isscalar(allowStatementReview), ...
        "Statement review flag must be a scalar logical.");
    assert_saved_configuration();
    project = currentProject;
    root = project.RootFolder;
    config = engineering_project_config(root);
    [audit, auditFolder] = audit_verification_evidence(runFolder);
    runFolder = string(audit.run_folder);
    exports = dir(fullfile(auditFolder,"strictdoc_export","**","index.json"));
    assert(numel(exports) == 1, "Current requirements export unavailable.");
    parent = fullfile(config.artifacts,"verification","reevaluations");
    if ~isfolder(parent), mkdir(parent); end
    previewFolder = string(tempname(parent));
    [ok,message] = mkdir(previewFolder);
    assert(ok,"%s",message);
    copy_checked(fullfile(auditFolder,"audit.json"),fullfile(previewFolder,"audit.json"));
    copy_checked(fullfile(auditFolder,"source_before.json"),fullfile(previewFolder,"audit_source_before.json"));
    copy_checked(fullfile(exports(1).folder,exports(1).name),fullfile(previewFolder,"requirements.json"));
    invoke_guard("prepare");

    db = import_requirements(fullfile(previewFolder,"requirements.json"));
    old = load(fullfile(runFolder,"campaign.mat"),"results");
    mapping = readtable(fullfile(runFolder,"test_evidence.csv"),TextType="string");
    results = db.criteria([],:);
    results.value = zeros(0,1);
    results.passed = false(0,1);
    results.numerical_tolerance = zeros(0,1);
    results.status = strings(0,1);
    results.error_message = strings(0,1);
    results.test_id = strings(0,1);
    comparison = table();
    skipped = table(strings(0,1),strings(0,1),'VariableNames',{'test_id','reason'});
    for i = 1:height(db.tests)
        id = db.tests.test_id(i);
        entry = mapping(mapping.test_id == id,:);
        previous = old.results(old.results.test_id == id,:);
        if isempty(entry) || isempty(previous) || any(~ismember(previous.status,["PASS","FAIL"]))
            skipped(end+1,:) = {id,"No complete historical execution"};
            continue
        end
        assert(height(entry) == 1, "Duplicate evidence reference.");
        evidence = load(fullfile(runFolder,entry.evidence_file),"metrics","units","error_details");
        assert(strlength(string(evidence.error_details)) == 0, "Historical test has execution error.");
        links = db.relations(db.relations.source_id == id & db.relations.role == "Evaluates",:);
        criteria = db.criteria(ismember(db.criteria.criterion_id,links.target_id),:);
        [report, delta] = reevaluate_test_metrics(evidence.metrics,evidence.units,previous,criteria,id);
        results = [results;report];
        if isempty(comparison), comparison = delta; else, comparison = [comparison;delta]; end
    end
    assert(~isempty(results), "No complete historical test available for reevaluation.");
    rvm = build_rvm(db,results);
    [coverage,summary] = assess_coverage(db,rvm);
    classification = "PREVIEW_ONLY_NOT_FORMAL_VERIFICATION";
    save(fullfile(previewFolder,"reevaluation.mat"),"results","comparison","db","rvm", ...
        "coverage","summary","skipped","runFolder","classification","-v7.3");
    writetable(comparison,fullfile(previewFolder,"comparison.csv"));
    writetable(skipped,fullfile(previewFolder,"skipped_tests.csv"));
    workbook = export_verification_report(db,results,rvm,coverage,summary, ...
        fullfile(previewFolder,"Reevaluation_Preview.xlsx"));
    metadata = table(["Classification";"Source run";"Simulation executions";"Scope"], ...
        [classification;runFolder;"0";"Archived metrics only; engineering review required"], ...
        'VariableNames',{'field','value'});
    writetable(metadata,workbook,Sheet="Preview",UseExcel=false);
    writetable(comparison,workbook,Sheet="Comparison",UseExcel=false);
    writetable(skipped,workbook,Sheet="SkippedTests",UseExcel=false);
    assert_saved_configuration();
    invoke_guard("finish");
    disp(comparison(:,["test_id","criterion_id","value","previous_status","preview_status"]));
    fprintf("Preview only. Simulations executed: 0. Evidence: %s\n",previewFolder);

    function invoke_guard(action)
        executable = config.python;
        script = fullfile(config.tools,"verification_reevaluation.py");
        flag = "";
        if allowStatementReview, flag = " --allow-statement-review"; end
        command = sprintf('"%s" "%s" %s "%s" "%s" "%s"%s', ...
            executable,script,action,root,runFolder,previewFolder,flag);
        [status,output] = system(command);
        assert(status == 0,"%s",output);
    end
end

function copy_checked(source,destination)
    [ok,message] = copyfile(source,destination);
    assert(ok,"%s",message);
end
