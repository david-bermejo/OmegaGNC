function tests = test_test_dependencies
    tests = functiontests(localfunctions);
end

function testTransitiveAndSharedDependencies(testCase)
    root = string(tempname);
    mkdir(root);
    cleanup = onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    names = fullfile(root,["sim.slx";"controller.slx";"config.sldd"; ...
        "interfaces.sldd";"nominal.m";"slow.m";"eval.m"]);
    for i = 1:numel(names)
        fid = fopen(names(i),'w'); assert(fid >= 0); fclose(fid);
    end
    G = digraph([1 2 3 6],[2 3 4 5],[],cellstr(names));
    test_id = ["TC-1";"TC-1";"TC-1";"TC-2";"TC-2";"TC-2"];
    role = repmat(["Model";"Scenario";"Evaluator"],2,1);
    file = names([1 5 7 1 6 7]);
    entry_point = file;
    seeds = table(test_id,role,entry_point,file);
    index = build_test_dependency_index(G,seeds,root);
    verifyTrue(testCase,all(index.status == "FOUND"));
    verifyEqual(testCase,find_dependency_impact(index,"interfaces.sldd"), ...
        ["TC-1";"TC-2"]);
    verifyEqual(testCase,find_dependency_impact(index,"slow.m"),"TC-2");
    verifyEqual(testCase,find_dependency_impact(index,"nominal.m"), ...
        ["TC-1";"TC-2"]);
    verifyEmpty(testCase,find_dependency_impact(index,"unrelated.m"));
end

function testMissingAndUnindexedEntries(testCase)
    root = string(tempname);
    mkdir(root);
    cleanup = onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    file = fullfile(root,"existing.m");
    fid = fopen(file,'w'); assert(fid >= 0); fclose(fid);
    G = digraph();
    test_id = ["TC-1";"TC-2"];
    role = ["Scenario";"Scenario"];
    entry_point = ["existing";"missing"];
    file = [file; ""];
    seeds = table(test_id,role,entry_point,file);
    index = build_test_dependency_index(G,seeds,root);
    verifyEqual(testCase,index.status,["NOT_IN_GRAPH";"MISSING_ENTRY"]);
end

function testRepeatedSeedsAndCycle(testCase)
    root = string(tempname);
    mkdir(root);
    cleanup = onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    names = fullfile(root,["shared.m";"controller.m";"missing.m";"other.m"]);
    for i = [1 2 4]
        fid = fopen(names(i),'w'); assert(fid >= 0); fclose(fid);
    end
    G = digraph([1 2 2],[2 1 3],[],cellstr(names));
    test_id = repelem("TC-"+string((1:300)'),2,1);
    role = repmat(["Model";"Evaluator"],300,1);
    entry_point = repmat(["shared";"controller"],300,1);
    file = repmat(names(1:2),300,1);
    seeds = table(test_id,role,entry_point,file);
    [index, stats] = build_test_dependency_index(G,seeds,root);
    verifyEqual(testCase,stats.seed_count,600);
    verifyEqual(testCase,stats.graph_traversals,2);
    verifyEqual(testCase,stats.reachable_nodes,3);
    verifyEqual(testCase,height(index),1800);
    verifyEqual(testCase,nnz(index.status=="UNRESOLVED_NODE"),600);
    verifyEqual(testCase,index,reference_index(G,seeds,root));
end

function testExternalAndAmbiguous(testCase)
    root = string(tempname); mkdir(root);
    other = string(tempname); mkdir(other);
    cleanup = onCleanup(@() cleanup_two(root,other)); %#ok<NASGU>
    a = fullfile(root,"a.m"); b = fullfile(other,"b.m");
    for f = [a b]
        fid = fopen(f,'w'); assert(fid>=0); fclose(fid);
    end
    % Distinct graph names with identical normalized keys.
    alias = replace(a,"/","\");
    if alias == a, alias = replace(a,"\","/"); end
    G = digraph([1 3],[3 4],[],cellstr([a;alias;b;fullfile(other,"missing.m")]));
    test_id = ["A";"B";"C"]; role = repmat("Model",3,1);
    entry_point = ["a";"b";"missing"];
    file = [a;b;""];
    seeds = table(test_id,role,entry_point,file);
    [index,stats] = build_test_dependency_index(G,seeds,root);
    verifyEqual(testCase,index,reference_index(G,seeds,root));
    verifyEqual(testCase,index.status,["AMBIGUOUS_ENTRY";"FOUND";"UNRESOLVED_NODE";"MISSING_ENTRY"]);
    verifyEqual(testCase,index.scope,["Project";"External";"Unknown";"Unknown"]);
    verifyEqual(testCase,stats.graph_traversals,1);
end

function testEmptyAndDuplicateSeeds(testCase)
    root = string(tempname); mkdir(root);
    cleanup = onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    a = fullfile(root,"a.m"); fid=fopen(a,'w'); assert(fid>=0); fclose(fid);
    G=digraph([],[],[],cellstr(a));
    test_id=["A";"A"]; role=["Model";"Model"]; entry_point=["a";"a"]; file=[a;a];
    seeds=table(test_id,role,entry_point,file);
    [index,stats]=build_test_dependency_index(G,seeds,root);
    verifyEqual(testCase,height(index),1);
    verifyEqual(testCase,stats.graph_traversals,1);
    [empty,stats]=build_test_dependency_index(G,seeds([],:),root);
    verifyEqual(testCase,empty,index([],:));
    verifyEqual(testCase,stats.graph_traversals,0);
end

function testGeneratedCompilationCacheClassification(testCase)
    root=string(tempname); mkdir(root);
    cleanup=onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    artifacts=fullfile(root,"output"); mkdir(artifacts);
    a=fullfile(root,"model.slx");
    cache=fullfile(artifacts,"model.slxc");
    generated=fullfile(artifacts,"runtime.m");
    other=fullfile(root,"tracked.slxc");
    for f=[a,cache,generated,other]
        fid=fopen(f,'w'); assert(fid>=0); fclose(fid);
    end
    G=digraph([1 1 1],[2 3 4],[],cellstr([a;cache;generated;other]));
    seeds=table("TC-1","Model","model",a, ...
        'VariableNames',{'test_id','role','entry_point','file'});
    index=build_test_dependency_index(G,seeds,root,artifacts);
    verifyEqual(testCase,index.scope(index.file==cache),"Generated");
    verifyEqual(testCase,index.status(index.file==cache),"DERIVED_CACHE");
    verifyEqual(testCase,index.status(index.file==generated),"FOUND");
    verifyEqual(testCase,index.scope(index.file==generated),"Generated");
    verifyEqual(testCase,index.scope(index.file==other),"Project");
    verifyEmpty(testCase,find_dependency_impact(index,"output/model.slxc"));
end

function cleanup_two(a,b)
    rmdir(a,'s'); rmdir(b,'s');
end
function index = reference_index(G, seeds, root)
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
