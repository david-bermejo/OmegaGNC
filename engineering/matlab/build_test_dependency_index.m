function [index, stats] = build_test_dependency_index(G, seeds, root, artifacts)
%BUILD_TEST_DEPENDENCY_INDEX Expand entry points in a native dependency graph.
% Edges point from dependent to required file. Preserve per-role rows and
% the original ordering, but traverse each distinct resolved node only once.
    if nargin < 4, artifacts = ""; end
    columns = {'test_id','role','entry_point','artifact','scope','status','file'};
    names = strings(0,1);
    if numnodes(G) > 0, names = string(G.Nodes.Name); end
    names = names(:);
    keys = path_key(names);
    [uniqueKeys,~,groups] = unique(keys);
    counts = zeros(0,1);
    firstNodes = zeros(0,1);
    if ~isempty(groups)
        counts = accumarray(groups,1);
        firstNodes = accumarray(groups,(1:numel(groups))',[],@min);
    end
    files = string(seeds.file(:));
    [uniqueFiles,~,fileGroup] = unique(files,'stable');
    exists = isfile(uniqueFiles);
    [matched,keyIndex] = ismember(path_key(uniqueFiles),uniqueKeys);
    byFile = cell(numel(uniqueFiles),1);
    byNode = cell(numel(names),1);
    fileNode = zeros(numel(uniqueFiles),1);
    reached = false(numel(names),1);
    walks = 0;
    for i = 1:numel(uniqueFiles)
        file = uniqueFiles(i);
        if file == "" || ~exists(i)
            % The missing-entry artifact depends on the individual seed name.
            continue
        end
        if ~matched(i) || counts(keyIndex(i)) > 1
            status = "NOT_IN_GRAPH";
            if matched(i), status = "AMBIGUOUS_ENTRY"; end
            [artifact,scope] = artifact_path(file,root,true);
            byFile{i} = [artifact,scope,status,file];
            continue
        end
        node = firstNodes(keyIndex(i));
        if isempty(byNode{node})
            visited = bfsearch(G,node);
            byNode{node} = visited(:);
            reached(visited) = true;
            walks = walks + 1;
        end
        fileNode(i) = node;
    end

    % Only stat reachable graph nodes; unrelated files (including large
    % external trees) need not be inspected by the framework index.
    reachedNames = names(reached);
    nodeExists = isfile(reachedNames);
    [nodeArtifact,nodeScope] = artifact_path(reachedNames,root,nodeExists);
    nodeStatus = repmat("FOUND",numel(reachedNames),1);
    nodeStatus(~nodeExists) = "UNRESOLVED_NODE";
    nodeRows = [nodeArtifact,nodeScope,nodeStatus,reachedNames];
    rowOfNode = zeros(numel(names),1);
    rowOfNode(reached) = (1:nnz(reached))';
    for i = find(fileNode > 0)'
        byFile{i} = nodeRows(rowOfNode(byNode{fileNode(i)}),:);
    end

    % Assemble in contiguous blocks instead of repeatedly growing a table.
    blocks = cell(height(seeds),1);
    for i = 1:height(seeds)
        rows = byFile{fileGroup(i)};
        if isempty(rows)
            rows = [string(seeds.entry_point(i)),"Unknown","MISSING_ENTRY",files(i)];
        end
        prefix = [string(seeds.test_id(i)),string(seeds.role(i)),string(seeds.entry_point(i))];
        blocks{i} = [repmat(prefix,size(rows,1),1),rows];
    end
    if isempty(blocks)
        matrix = strings(0,7);
    else
        matrix = vertcat(blocks{:});
    end
    index = unique(array2table(matrix,'VariableNames',columns),'rows','stable');
    % Only known Simulink build-cache files below the configured output tree
    % are excluded from source impact. Preserve the rows for diagnostics;
    % other generated dependencies remain conservative, not silently ignored.
    if strlength(string(artifacts)) > 0
        prefix = strip(path_key(artifacts),'right','/') + "/";
        inOutputs = startsWith(path_key(index.file),prefix);
        index.scope(inOutputs & index.scope=="Project") = "Generated";
        entryFiles = string(seeds.file(:));
        isEntry = ismember(path_key(index.file),path_key(entryFiles));
        cache = inOutputs & endsWith(path_key(index.file),".slxc",IgnoreCase=true) & ...
            ~isEntry & index.status=="FOUND";
        index.status(cache) = "DERIVED_CACHE";
    end
    stats = struct('seed_count',height(seeds),'unique_seed_files',numel(uniqueFiles), ...
        'graph_nodes',numnodes(G),'graph_edges',numedges(G), ...
        'graph_traversals',walks,'reachable_nodes',nnz(reached), ...
        'index_rows',height(index));
end

function [artifact,scope] = artifact_path(file,root,exists)
    normalized = replace(string(file),"\","/");
    root = strip(replace(string(root),"\","/"),'right','/');
    prefix = root + "/";
    inside = startsWith(path_key(normalized),path_key(prefix));
    artifact = normalized;
    artifact(inside) = extractAfter(normalized(inside),strlength(prefix));
    scope = repmat("Unknown",size(normalized));
    scope(exists) = "External";
    scope(inside) = "Project";
end

function key = path_key(path)
    key = replace(string(path),"\","/");
    if ispc, key = lower(key); end
end
