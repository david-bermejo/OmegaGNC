function [report, equivalent] = benchmark_dependency_analysis()
%BENCHMARK_DEPENDENCY_ANALYSIS Compare one full native refresh with two graph reads.
% No simulation or evidence reuse. A fresh requirements export is made once.
% Run without concurrent edits or MATLAB processes modifying this project.
    [reference, ~, db, ~, a] = assess_test_dependencies([],"full");
    [first, ~, ~, ~, b] = assess_test_dependencies(db,"existing");
    [second, ~, ~, ~, c] = assess_test_dependencies(db,"existing");
    equivalent = [true; isequal(sortrows(reference),sortrows(first)); ...
        isequal(sortrows(reference),sortrows(second))];
    mode = ["full";"existing_1";"existing_2"];
    native_seconds = [a.native_seconds;b.native_seconds;c.native_seconds];
    graph_read_seconds = [a.graph_read_seconds;b.graph_read_seconds;c.graph_read_seconds];
    seed_seconds = [a.seed_seconds;b.seed_seconds;c.seed_seconds];
    index_seconds = [a.index_seconds;b.index_seconds;c.index_seconds];
    graph_nodes = [a.stats.graph_nodes;b.stats.graph_nodes;c.stats.graph_nodes];
    graph_edges = [a.stats.graph_edges;b.stats.graph_edges;c.stats.graph_edges];
    seeds = [a.stats.seed_count;b.stats.seed_count;c.stats.seed_count];
    traversals = [a.stats.graph_traversals;b.stats.graph_traversals;c.stats.graph_traversals];
    index_rows = [a.stats.index_rows;b.stats.index_rows;c.stats.index_rows];
    report = table(mode,native_seconds,graph_read_seconds,seed_seconds,index_seconds, ...
        graph_nodes,graph_edges,seeds,traversals,index_rows,equivalent);
    disp(report);
    assert(all(equivalent),'Engineering:Dependencies:BenchmarkMismatch', ...
        'Existing and freshly refreshed dependency indexes differ. Investigate before relying on the graph.');
end
