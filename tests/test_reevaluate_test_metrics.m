function tests = test_reevaluate_test_metrics
tests = functiontests(localfunctions);
end

function testChangedLimit(testCase)
    [m,u,old,c] = fixture();
    c.limit = 5;
    [report,delta] = reevaluate_test_metrics(m,u,old,c,"T1");
    verifyEqual(testCase,report.status,"FAIL");
    verifyEqual(testCase,delta.previous_status,"PASS");
    verifyEqual(testCase,delta.preview_status,"FAIL");
    verifyEqual(testCase,delta.value,5.83);
end

function testRejectChangedUnit(testCase)
    [m,u,old,c] = fixture();
    c.unit = "ms";
    verifyError(testCase,@() reevaluate_test_metrics(m,u,old,c,"T1"), ...
        'Engineering:Evidence:CriterionMismatch');
end

function testRejectChangedMeasurement(testCase)
    [m,u,old,c] = fixture();
    m.settling_time = 5;
    verifyError(testCase,@() reevaluate_test_metrics(m,u,old,c,"T1"), ...
        'Engineering:Evidence:MeasurementMismatch');
end

function [m,u,old,c] = fixture()
    m.settling_time = 5.83;
    u.settling_time = "s";
    c = table("C1","R1","settling_time","<=",6,"s", ...
        'VariableNames',{'criterion_id','requirement_id','metric','operator','limit','unit'});
    old = verify_metrics(m,u,c);
    old.test_id = "T1";
end
