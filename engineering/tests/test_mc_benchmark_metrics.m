function tests = test_mc_benchmark_metrics
    tests = functiontests(localfunctions);
end
function testIdentical(testCase)
    a=example();
    verifyTrue(testCase,compare_mc_benchmark_metrics(a,a));
end
function testDifferentSample(testCase)
    a=example(); b=a; b.metrics{2}.x=1.01;
    verifyFalse(testCase,compare_mc_benchmark_metrics(a,b));
end
function testBoolean(testCase)
    a=example(); b=a; b.metrics{2}.event=false;
    verifyFalse(testCase,compare_mc_benchmark_metrics(a,b));
end
function testMissing(testCase)
    a=example(); b=a; b.status(2)="ERROR";
    verifyFalse(testCase,compare_mc_benchmark_metrics(a,b));
end
function testNonfinite(testCase)
    a=example(); a.metrics{2}.x=NaN;
    verifyFalse(testCase,compare_mc_benchmark_metrics(a,a));
end
function a=example()
    a.sample_ids=[1;2]; a.status=["OK";"OK"];
    a.metrics={struct('x',1,'event',true);struct('x',1,'event',true)};
    a.units={struct('x',"s",'event',"1");struct('x',"s",'event',"1")};
end
