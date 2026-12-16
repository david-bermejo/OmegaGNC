function requirements = open_design_element(designID, db)
%OPEN_DESIGN_ELEMENT Navigate to a declared model/block and return its allocations.
    if nargin < 2
        [~,~,~,db] = assess_design_traceability();
    end
    project = currentProject;
    element = db.design(db.design.design_id == string(designID),:);
    assert(height(element) == 1, "Unknown design ID: %s", designID);
    [status, location, detail] = resolve_design_element(element, project.RootFolder);
    assert(status == "RESOLVED", "%s: %s", status, detail);
    if element.type == "SimulinkBlock"
        open_system(get_param(char(location), 'Parent'));
        hilite_system(char(location));
    else
        open_system(char(location));
    end
    links = db.relations(db.relations.source_id == string(designID) & ...
        db.relations.role == "AllocatedFrom",:);
    requirements = db.requirements(ismember(db.requirements.requirement_id, ...
        links.target_id),:);
end
