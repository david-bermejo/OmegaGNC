function [plan, details] = build_reverification_plan(testIDs, oldIndex, newIndex, audit, oldResults, historicalAvailable)
%BUILD_REVERIFICATION_PLAN Advisory only: never authorizes reuse of evidence.
% Unknown source changes and changes to V&V infrastructure require all tests.
    testIDs = string(testIDs(:));
    plan = table(testIDs, repmat("REVIEW",numel(testIDs),1), ...
        repmat("No impact detected by available analysis; not cleared for reuse",numel(testIDs),1), ...
        'VariableNames',{'test_id','action','reason'});
    details = struct('unmapped_files',strings(0,1), ...
        'technical_candidates',strings(0,1),'semantic_candidates',strings(0,1));
    if ~historicalAvailable || ~ismember(string(audit.status),["CURRENT","STALE"]) || ...
            string(audit.integrity) ~= "PASS" || string(audit.matlab_environment) ~= "MATCH" || ...
            ~ismember(string(audit.original_source_state),["UNCHANGED_CLEAN","UNCHANGED_DIRTY"]) || ...
            ~isempty(audit.tool_changes) || ~isstruct(audit.impact)
        mark(testIDs,"Missing or unsuitable historical baseline, audit or tool identity");
        return
    end
    files = replace(string(audit.changed_files(:)),"\","/");
    % Only explicitly classified, non-entry compilation caches are omitted.
    % Unknown/generated source dependencies still require engineering review.
    oldIndex = oldIndex(~(oldIndex.scope=="Generated" & oldIndex.status=="DERIVED_CACHE"),:);
    newIndex = newIndex(~(newIndex.scope=="Generated" & newIndex.status=="DERIVED_CACHE"),:);
    combined = [oldIndex;newIndex];
    details.technical_candidates = find_dependency_impact(combined,files);
    details.semantic_candidates = string(audit.impact.candidate_tests(:));
    mark(details.technical_candidates,"Changed technical dependency");
    mark(details.semantic_candidates,"Changed semantic dependency");

    % A change outside the discovered dependency graph may affect any test.
    % Requirements source changes are intentionally conservative too: the
    % semantic export does not capture every document/configuration property.
    for k = 1:numel(files)
        file = files(k);
        shared = startsWith(file,["engineering/","verification/","tools/","requirements/"],IgnoreCase=true) || ...
            ismember(lower(file),["engineering.toml","requirements.txt","matlab.toml",".gitignore",".gitattributes"]);
        % A metrics file may be a test-specific dependency, but for now all
        % changes under verification/ are treated as shared infrastructure.
        if shared || isempty(find_dependency_impact(combined,file))
            details.unmapped_files(end+1,1) = file;
        end
    end
    if ~isempty(details.unmapped_files)
        mark(testIDs,"Shared infrastructure or unclassified source change");
    end

    cols = ["role","entry_point","artifact","scope","status"];
    for k = 1:numel(testIDs)
        id = testIDs(k);
        a = oldIndex(oldIndex.test_id == id,:);
        b = newIndex(newIndex.test_id == id,:);
        if isempty(a) || isempty(b) || any(a.status ~= "FOUND") || ...
                any(b.status ~= "FOUND") || any(a.scope ~= "Project") || any(b.scope ~= "Project")
            mark(id,"Missing, unresolved or external static dependency");
        elseif ~isequal(sortrows(unique(a(:,cols))),sortrows(unique(b(:,cols))))
            mark(id,"Static dependency set changed");
        end
        previous = oldResults(oldResults.test_id == id,:);
        if isempty(previous) || any(~ismember(previous.status,["PASS","FAIL"]))
            mark(id,"No complete historical execution verdict");
        end
    end

    function mark(ids,reason)
        mask = ismember(plan.test_id,ids);
        fresh = mask & plan.action == "REVIEW";
        repeated = mask & ~fresh;
        plan.action(mask) = "RUN";
        plan.reason(fresh) = reason;
        plan.reason(repeated) = plan.reason(repeated) + "; " + reason;
    end
end
