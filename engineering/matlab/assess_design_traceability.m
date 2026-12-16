function [elements, coverage, summary, db] = assess_design_traceability(db)
%ASSESS_DESIGN_TRACEABILITY Check declared design links without simulation.
% With no input, export the current StrictDoc specification to a fresh folder.
    project = currentProject;
    root = project.RootFolder;
    assert_saved_configuration();
    if nargin == 0
        config = engineering_project_config(root);
        folder = fullfile(config.artifacts, "design");
        if ~isfolder(folder), mkdir(folder); end
        exportFolder = tempname(folder);
        export_requirements(exportFolder, config);
        files = dir(fullfile(exportFolder, "**", "index.json"));
        assert(numel(files) == 1, "Expected exactly one StrictDoc export.");
        db = import_requirements(fullfile(files(1).folder, files(1).name));
    end
    elements = db.design;
    n = height(elements);
    elements.resolution_status = strings(n,1);
    elements.location = strings(n,1);
    elements.detail = strings(n,1);
    links = db.relations(db.relations.role == "AllocatedFrom", :);
    elements.requirement_count = zeros(n,1);
    for i = 1:n
        [status, location, detail] = resolve_design_element(elements(i,:), root);
        elements.resolution_status(i) = status;
        elements.location(i) = location;
        elements.detail(i) = detail;
        elements.requirement_count(i) = nnz(links.source_id == elements.design_id(i));
    end
    coverage = db.requirements(:, ["requirement_id", "title", "status"]);
    coverage.allocation_count = zeros(height(coverage),1);
    coverage.resolved_count = zeros(height(coverage),1);
    coverage.design_status = repmat("NOT ALLOCATED",height(coverage),1);
    resolved = elements.design_id(elements.resolution_status == "RESOLVED");
    for i = 1:height(coverage)
        ids = links.source_id(links.target_id == coverage.requirement_id(i));
        coverage.allocation_count(i) = numel(ids);
        coverage.resolved_count(i) = nnz(ismember(ids,resolved));
        if coverage.status(i) == "Retired"
            coverage.design_status(i) = "RETIRED";
        elseif ~isempty(ids)
            if all(ismember(ids,resolved))
                coverage.design_status(i) = "RESOLVED";
            else
                coverage.design_status(i) = "UNRESOLVED";
            end
        end
    end
    active = coverage.status ~= "Retired";
    indicator = ["Active requirements with design allocation"; ...
        "Active requirements with all design links resolved"; ...
        "Registered design elements resolved"; ...
        "Registered design elements with allocation"];
    numerator = [nnz(active & coverage.allocation_count > 0); ...
        nnz(active & coverage.design_status == "RESOLVED"); ...
        nnz(elements.resolution_status == "RESOLVED"); ...
        nnz(elements.requirement_count > 0)];
    denominator = [nnz(active); nnz(active); n; n];
    percent = 100*numerator./denominator;
    summary = table(indicator,numerator,denominator,percent);
    assert_saved_configuration();
    disp(summary);
end
