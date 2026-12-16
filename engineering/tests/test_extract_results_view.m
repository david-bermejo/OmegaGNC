function tests = test_extract_results_view
    tests = functiontests(localfunctions);
end

function testDeterministic(testCase)
    e.test = table("T", "Example", 1, 'VariableNames',{'test_id','title','sample_count'});
    e.metrics = struct('error',0.1); e.units = struct('error',"rad");
    e.simOut = []; e.monte_carlo = []; e.error_details = "";
    v = extract_results_view(e,12,100);
    verifyEqual(testCase,v.sample_count,1);
    verifyEqual(testCase,v.metrics{1}.values,{0.1});
    verifyEqual(testCase,v.status,{'OK'});
end

function testMonteCarloAlignment(testCase)
    e.test = table("T", "Example", 3, 'VariableNames',{'test_id','title','sample_count'});
    e.monte_carlo = struct('sample_count',3,'status',["OK";"ERROR";"OK"], ...
        'metrics',{{struct('x',1),[],struct('x',3)}}, ...
        'units',{{struct('x',"s"),[],struct('x',"s")}}, ...
        'parameters',"J",'draws',[8;10;12],'simOut',{{[],[],[]}});
    v = extract_results_view(e,12,100);
    verifyEqual(testCase,v.sample_count,3);
    verifyEqual(testCase,v.metrics{1}.values{1},1);
    verifyTrue(testCase,isnan(v.metrics{1}.values{2}));
    verifyEqual(testCase,v.metrics{1}.values{3},3);
    verifyEqual(testCase,v.parameters{1}.values,{8,10,12});
end

function testSignalExtraction(testCase)
    e.test = table("T", "Example", 1, 'VariableNames',{'test_id','title','sample_count'});
    e.metrics = struct('x',1); e.units = struct('x',"s"); e.error_details = "";
    s = Simulink.SimulationData.Signal;
    s.Name = 'reference'; s.Values = timeseries((0:10)',(0:10)');
    s.Values.DataInfo.Units = 'rad';
    d = Simulink.SimulationData.Dataset; d = d.addElement(s);
    e.simOut = struct('logsout',d);
    v = extract_results_view(e,1,4);
    verifyEqual(testCase,v.traces{1}.original_count,11);
    verifyEqual(testCase,numel(v.traces{1}.time),4);
    verifyEqual(testCase,v.traces{1}.time{end},10);
end
