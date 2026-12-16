function report = benchmark_dependency_index()
%BENCHMARK_DEPENDENCY_INDEX Synthetic scale test of the framework, not MATLAB's analyzer.
% 64 physical fixture files, four shared entry points, 100/500/1000 tests.
    root = string(tempname); mkdir(root);
    cleanup = onCleanup(@() rmdir(root,'s')); %#ok<NASGU>
    names = fullfile(root,"node_"+string((1:64)')+".m");
    for i = 1:numel(names)
        fid = fopen(names(i),'w'); assert(fid>=0); fclose(fid);
    end
    G = digraph(1:63,2:64,[],cellstr(names));
    test_count = [100;500;1000];
    seed_count = 4*test_count;
    traversal_count = zeros(size(test_count));
    index_rows = zeros(size(test_count));
    seconds = zeros(size(test_count));
    for i = 1:numel(test_count)
        n = test_count(i);
        test_id = repelem("TC-"+string((1:n)'),4,1);
        role = repmat(["Model";"Scenario";"Evaluator";"Adapter"],n,1);
        entry_point = repmat(["node_1";"node_2";"node_3";"node_4"],n,1);
        file = repmat(names(1:4),n,1);
        seeds = table(test_id,role,entry_point,file);
        timer = tic;
        [index, stats] = build_test_dependency_index(G,seeds,root);
        seconds(i) = toc(timer);
        traversal_count(i) = stats.graph_traversals;
        index_rows(i) = height(index);
        assert(traversal_count(i)==4 && index_rows(i)==n*sum(61:64), ...
            'Engineering:Dependencies:BenchmarkMismatch','Synthetic index count mismatch.');
    end
    report = table(test_count,seed_count,traversal_count,index_rows,seconds);
    disp(report);
end
