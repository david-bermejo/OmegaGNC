function partitions = local_mc_partitions(count,workers)
%LOCAL_MC_PARTITIONS Partition sample IDs once, independently of scheduling.
    validateattributes(count,{'numeric'},{'scalar','integer','positive','finite'});
    validateattributes(workers,{'numeric'},{'scalar','integer','positive','<=',count,'finite'});
    edges = floor((0:workers)*count/workers);
    partitions = cell(workers,1);
    for w=1:workers
        partitions{w} = (edges(w)+1:edges(w+1))';
    end
end
