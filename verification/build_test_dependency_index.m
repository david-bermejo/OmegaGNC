function index = build_test_dependency_index(G, seeds, root)
%BUILD_TEST_DEPENDENCY_INDEX Expand entry points in a native dependency graph.
% Graph direction: dependent file -> required file (MATLAB Project API).
% Keep separate rows for different seed roles to explain each dependency.
    names = strings(0,1);
    if numnodes(G) > 0
        names = string(G.Nodes.Name);
    end
    keys = path_key(names);
    index = table('Size',[0 7], ...
        'VariableTypes', repmat({'string'},1,7), ...
        'VariableNames', {'test_id','role','entry_point','artifact', ...
        'scope','status','file'});

    for i = 1:height(seeds)
        seed = seeds(i,:);
        if seed.file == "" || ~isfile(seed.file)
            index(end+1,:) = {seed.test_id,seed.role,seed.entry_point, ...
                seed.entry_point,"Unknown","MISSING_ENTRY",seed.file};
            continue
        end
        hits = find(keys == path_key(seed.file));
        if isempty(hits)
            append(seed,seed.file,"NOT_IN_GRAPH");
            continue
        elseif numel(hits) > 1
            append(seed,seed.file,"AMBIGUOUS_ENTRY");
            continue
        end

        % Numeric node IDs avoid case/path spelling issues during traversal.
        % Include the entry point even if it has no outgoing edges.
        visited = bfsearch(G,hits(1));
        for j = 1:numel(visited)
            file = names(visited(j));
            if isfile(file)
                append(seed,file,"FOUND");
            else
                append(seed,file,"UNRESOLVED_NODE");
            end
        end
    end
    index = unique(index,'rows','stable');

    function append(seed,file,status)
        [artifact,scope] = artifact_path(file,root);
        index(end+1,:) = {seed.test_id,seed.role,seed.entry_point, ...
            artifact,scope,status,file};
    end
end

function [artifact,scope] = artifact_path(file,root)
    % Use project-relative paths for comparison with Git provenance records.
    file = replace(string(file),"\","/");
    root = strip(replace(string(root),"\","/"),'right','/');
    prefix = root + "/";
    if startsWith(path_key(file),path_key(prefix))
        artifact = extractAfter(file,strlength(prefix));
        scope = "Project";
    elseif isfile(file)
        artifact = file;
        scope = "External";
    else
        artifact = file;
        scope = "Unknown";
    end
end

function key = path_key(path)
    key = replace(string(path),"\","/");
    if ispc, key = lower(key); end
end
