function [plan, details, auditFolder] = plan_reverification(runFolder)
%PLAN_REVERIFICATION Explicit, advisory impact planning; no simulation.
% Never use the existing native graph as if it were refreshed for this audit.
    assert(nargin == 1, "Specify the historical campaign folder explicitly.");
    [audit, auditFolder] = audit_verification_evidence(runFolder);
    runFolder = string(audit.run_folder);
    exports = dir(fullfile(auditFolder,"strictdoc_export","**","index.json"));
    assert(numel(exports)==1,"Current specification unavailable; cannot plan reverification.");
    exportFile = fullfile(exports(1).folder,exports(1).name);
    db = import_requirements(exportFile);
    empty = array2table(strings(0,7),'VariableNames', ...
        {'test_id','role','entry_point','artifact','scope','status','file'});
    oldIndex = empty;
    newIndex = empty;
    oldResults = table(strings(0,1),strings(0,1), ...
        'VariableNames',{'test_id','status'});
    historicalAvailable = false;
    dependencyAnalysis = struct('freshness',"NOT_REQUESTED");
    if string(audit.integrity)=="PASS"
        manifest = jsondecode(fileread(fullfile(runFolder,"manifest.json")));
        name = matlab.lang.makeValidName('dependencies.mat');
        if isfield(manifest.artifacts_sha256,name) && ...
                isfile(fullfile(runFolder,"dependencies.mat"))
            archived = load(fullfile(runFolder,"dependencies.mat"),"dependencyIndex","dependencyAnalysis");
            % Older snapshots without recorded native refresh provenance and
            % experimental cached graphs are not eligible for selective planning.
            if isfield(archived,'dependencyAnalysis') && isfield(archived,'dependencyIndex')
                meta = archived.dependencyAnalysis;
                if isfield(meta,'schema_version') && isequal(meta.schema_version,2) && ...
                        isfield(meta,'freshness') && string(meta.freshness)=="REFRESHED" && ...
                        isfield(meta,'requested_mode') && string(meta.requested_mode)=="full"
                    oldIndex = archived.dependencyIndex;
                    campaign = load(fullfile(runFolder,"campaign.mat"),"results");
                    oldResults = campaign.results;
                    historicalAvailable = true;
                end
            end
        end
    end
    eligible = historicalAvailable && ismember(string(audit.status),["CURRENT","STALE"]) && ...
        string(audit.matlab_environment)=="MATCH" && ...
        ismember(string(audit.original_source_state),["UNCHANGED_CLEAN","UNCHANGED_DIRTY"]) && ...
        isempty(audit.tool_changes) && isstruct(audit.impact);
    if eligible
        config = engineering_project_config();
        try
            [newIndex,~,~,~,dependencyAnalysis] = assess_test_dependencies(db,"full",config);
            % Re-use the original audit's source snapshot and export. The
            % existing audit tool detects changes during the native refresh.
            output = fullfile(auditFolder,"post_dependencies_audit.json");
            command = sprintf('"%s" "%s" "%s" "%s" "%s" --current-export "%s" --before-export "%s"', ...
                config.python,fullfile(config.tools,"verification_audit.py"),config.root, ...
                runFolder,output,exportFile,fullfile(auditFolder,"source_before.json"));
            [status,message] = system(command);
            assert(status==0,"%s",message);
            checked = jsondecode(fileread(output));
            historicalAvailable = string(checked.integrity)=="PASS" && ...
                ismember(string(checked.status),["CURRENT","STALE"]) && ...
                isstruct(checked.impact) && isempty(checked.tool_changes) && ...
                isequal(sort(string(checked.changed_files(:))),sort(string(audit.changed_files(:))));
        catch ME
            historicalAvailable = false;
            warning('Engineering:DependencySnapshot','Cannot qualify current dependency analysis: %s',ME.message);
        end
    else
        historicalAvailable = false;
        fprintf('No eligible historical dependency snapshot; skipping native analysis and recommending all tests.\n');
    end
    [plan, details] = build_reverification_plan(db.tests.test_id,oldIndex, ...
        newIndex,audit,oldResults,historicalAvailable);
    details.baseline = runFolder;
    details.advisory_only = true;
    save(fullfile(auditFolder,"reverification_plan.mat"),"plan","details","newIndex","dependencyAnalysis");
    writetable(plan,fullfile(auditFolder,"reverification_plan.csv"));
    disp(plan)
    fprintf("Recommended tests: %d/%d (advisory only).\n",nnz(plan.action == "RUN"),height(plan));
end
