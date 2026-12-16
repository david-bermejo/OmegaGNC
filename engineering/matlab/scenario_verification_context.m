function rows = scenario_verification_context(db,testID)
%SCENARIO_VERIFICATION_CONTEXT Project existing semantic links for one test.
% No new coverage, evidence, validation or verdict calculation.
    testID = string(testID);
    test = db.tests(db.tests.test_id==testID,:);
    assert(height(test)==1,'Engineering:ScenarioContext:Test','Expected exactly one test definition.');
    links = db.relations(db.relations.source_id==testID & db.relations.role=="Evaluates",:);
    assert(height(links)<=5000,'Engineering:ScenarioContext:Limit','Too many criteria for the scenario preview.');
    if isempty(links), rows=[]; return; end
    % The importer already validates uniqueness and relation identities.
    [found,criteriaIndex]=ismember(links.target_id,db.criteria.criterion_id);
    assert(all(found),'Engineering:ScenarioContext:Criterion','Unresolved criterion.');
    criteria=db.criteria(criteriaIndex,:);
    [found,requirementsIndex]=ismember(criteria.requirement_id,db.requirements.requirement_id);
    assert(all(found),'Engineering:ScenarioContext:Requirement','Unresolved requirement.');
    requirements=db.requirements(requirementsIndex,:);
    rows=repmat(struct('requirement_id',"",'requirement_title',"", ...
        'criterion_id',"",'metric',"",'operator',"",'limit',"",'unit',"",'purpose',""),height(links),1);
    for i=1:height(links)
        criterion=criteria(i,:);
        requirement=requirements(i,:);
        rows(i)=struct('requirement_id',string(requirement.requirement_id), ...
            'requirement_title',string(requirement.title),'criterion_id',string(criterion.criterion_id), ...
            'metric',string(criterion.metric),'operator',string(criterion.operator), ...
            'limit',string(mat2str(criterion.limit,17)),'unit',string(criterion.unit), ...
            'purpose',string(test.purpose));
    end
end
