function seed = mc_sample_seed(baseSeed,sampleID)
%MC_SAMPLE_SEED Version 1: match the validated local benchmark convention.
    validateattributes(baseSeed,{'numeric'},{'real','scalar','integer','>=',0,'<=',2^32-1,'finite'});
    validateattributes(sampleID,{'numeric'},{'real','scalar','integer','>=',1,'<=',2^32,'finite'});
    seed=mod(double(baseSeed)+double(sampleID),2^32);
end
