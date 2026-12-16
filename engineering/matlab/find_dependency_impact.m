function [candidateTests, matches] = find_dependency_impact(index, changedFiles)
%FIND_DEPENDENCY_IMPACT Find tests linked to changed project-relative files.
% A test absent from candidateTests is NOT proven unaffected.
    changedFiles = replace(string(changedFiles(:)),"\","/");
    artifacts = replace(index.artifact,"\","/");
    if ispc
        changedFiles = lower(changedFiles);
        artifacts = lower(artifacts);
    end
    matches = index(index.scope == "Project" & ...
        ismember(artifacts,changedFiles),:);
    candidateTests = unique(matches.test_id,'stable');
end
