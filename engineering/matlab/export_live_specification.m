function export_live_specification(db,folder)
%EXPORT_LIVE_SPECIFICATION Presentation projection of the already imported DB.
% No new export, graph analysis, simulation, coverage or evidence calculation.
    r=db.requirements; c=db.criteria; t=db.tests; d=db.design;
    entities=[project(r.requirement_id,"REQUIREMENT",r.title,r.document,r.status, ...
        "Category: "+r.category+newline+"Verification: "+r.verification_method+newline+newline+r.statement); ...
        project(c.criterion_id,"CRITERION",c.metric,c.document,repmat("",height(c),1), ...
        "Acceptance: "+c.metric+" "+c.operator+" "+string(compose("%.17g",c.limit))+" "+c.unit); ...
        project(t.test_id,"TEST_CASE",t.title,t.document,t.purpose, ...
        "Model: "+t.model+newline+"Scenario: "+t.scenario+newline+"Evaluator: "+t.evaluator+newline+"Samples: "+string(t.sample_count)); ...
        project(d.design_id,"DESIGN_ELEMENT",d.title,d.document,d.type, ...
        "Artifact: "+d.artifact)];
    links=db.relations(:,{'source_id','target_id','role'});
    assert(height(entities)<=100000 && height(links)<=300000, ...
        'Engineering:LiveSpecification:Limit','Live specification exceeds the display limits.');
    report=struct('schema_version',1,'entities',[],'relations',[]);
    if ~isempty(entities), report.entities=table2struct(entities); end
    if ~isempty(links), report.relations=table2struct(links); end
    payload=jsonencode(report);
    bytes=unicode2native(payload,'UTF-8');
    assert(numel(bytes)<=32*1024*1024,'Engineering:LiveSpecification:Limit','Live specification exceeds 32 MiB.');
    file=fopen(fullfile(folder,'live_specification.json'),'w','n','UTF-8');
    assert(file>=0,'Engineering:LiveSpecification:Write','Cannot write live specification.');
    cleanup=onCleanup(@() fclose(file)); %#ok<NASGU>
    assert(fwrite(file,bytes,'uint8')==numel(bytes),'Engineering:LiveSpecification:Write','Incomplete live specification.');
end

function rows=project(uid,kind,title,document,status,detail)
    uid=string(uid(:)); n=numel(uid);
    rows=table(uid,repmat(string(kind),n,1),string(title(:)),string(document(:)), ...
        string(status(:)),string(detail(:)), ...
        'VariableNames',{'uid','kind','title','document','status','detail'});
    for key=string(rows.Properties.VariableNames)
        column=rows.(key); column(ismissing(column))=""; rows.(key)=column;
    end
end
