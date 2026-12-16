
function db = import_requirements(filename)

    raw = jsondecode(fileread(filename));

    % Normalized requirements database
    db.requirements = table( ...
        'Size', [0 7], ...
        'VariableTypes', repmat({'string'}, 1, 7), ...
        'VariableNames', {'requirement_id', 'title', ...
        'statement', 'status', 'category', ...
        'verification_method', 'document'});

    db.criteria = table( ...
        'Size', [0 6], ...
        'VariableTypes', {'string', 'string', ...
        'string', 'double', 'string', 'string'}, ...
        'VariableNames', {'criterion_id', 'metric', ...
        'operator', 'limit', 'unit', 'document'});

    db.relations = table( ...
        'Size', [0 3], ...
        'VariableTypes', repmat({'string'}, 1, 3), ...
        'VariableNames', {'source_id', 'target_id', 'role'});
    
    db.tests = table( ...
        'Size', [0 10], ...
        'VariableTypes', [repmat({'string'}, 1, 7), {'double','double','string'}], ...
        'VariableNames', {'test_id', 'title', 'purpose', ...
        'model', 'scenario', 'evaluator', 'document', 'sample_count', 'seed', 'adapter'});

    db.design = table('Size', [0 5], ...
        'VariableTypes', repmat({'string'}, 1, 5), ...
        'VariableNames', {'design_id', 'title', 'type', 'artifact', 'document'});

    % Import all documents
    documents = as_cells(raw.DOCUMENTS);

    for i = 1:numel(documents)
        doc = documents{i};
        visit_nodes(doc.NODES, string(doc.TITLE));
    end

    % Validate unique identifiers
    ids = [
        db.requirements.requirement_id
        db.criteria.criterion_id
        db.tests.test_id
        db.design.design_id
    ];

    assert(all(strlength(ids) > 0), ...
        "Empty identifier detected.");

    assert(numel(unique(ids)) == numel(ids), ...
        "Duplicate identifiers detected.");

    % Validate traceability links
    assert(all(ismember(db.relations.source_id, ids)), ...
        "Unknown relation source.");

    assert(all(ismember(db.relations.target_id, ids)), ...
        "Unknown relation target.");

    % Resolve criterion-to-requirement relationships
    db.criteria.requirement_id = ...
        strings(height(db.criteria), 1);

    for i = 1:height(db.criteria)

        links = db.relations( ...
            db.relations.source_id == ...
            db.criteria.criterion_id(i) & ...
            db.relations.role == "Verifies", :);

        assert(height(links) == 1, ...
            "Criterion must verify exactly one requirement: %s", ...
            db.criteria.criterion_id(i));

        assert(ismember(links.target_id, ...
            db.requirements.requirement_id), ...
            "Invalid criterion target.");

        db.criteria.requirement_id(i) = links.target_id;

    end

    assert(all(ismember(db.tests.purpose, ...
        ["Verification", "Diagnostic"])), ...
        "Invalid test case purpose.");

    % Validate test-to-criterion relationships
    links = db.relations(db.relations.role == "Evaluates", :);

    assert(all(ismember(links.source_id, db.tests.test_id)), ...
        "Invalid Evaluates relation source.");

    assert(all(ismember(links.target_id, db.criteria.criterion_id)), ...
        "Invalid Evaluates relation target.");

    assert(height(unique(links)) == height(links), ...
        "Duplicate verification links.");

    assert(all(ismember(db.tests.test_id, links.source_id)), ...
        "Test case without acceptance criteria.");

    % Validate design allocations (unallocated elements remain visible).
    allocations = db.relations(db.relations.role == "AllocatedFrom", :);
    assert(all(ismember(allocations.source_id, db.design.design_id)), ...
        "Invalid allocation source.");
    assert(all(ismember(allocations.target_id, db.requirements.requirement_id)), ...
        "Invalid allocation target.");
    assert(height(unique(allocations)) == height(allocations), ...
        "Duplicate design allocations.");

    % Recursive document traversal
    function visit_nodes(nodes, document)

        items = as_cells(nodes);

        for k = 1:numel(items)

            node = items{k};

            switch string(node.x_NODE_TYPE)

                case "REQUIREMENT"

                    db.requirements(end+1,:) = {
                        string(node.UID), ...
                        string(node.TITLE), ...
                        string(node.STATEMENT), ...
                        string(node.STATUS), ...
                        string(node.CATEGORY), ...
                        string(node.VERIFICATION), ...
                        document
                    };

                case "CRITERION"

                    limit = str2double(node.LIMIT);
                    op = string(node.OPERATOR);

                    assert(isreal(limit) && isfinite(limit), ...
                        "Invalid criterion limit: %s", node.UID);

                    assert(ismember(op, ...
                        ["<=", ">=", "<", ">", "==", "~="]), ...
                        "Invalid operator: %s", op);

                    db.criteria(end+1,:) = {
                        string(node.UID), ...
                        string(node.METRIC), ...
                        op, ...
                        limit, ...
                        string(node.UNIT), ...
                        document
                    };
                
                case "DESIGN_ELEMENT"

                    kind = string(node.TYPE);
                    assert(ismember(kind, ["SimulinkModel", "SimulinkBlock"]), ...
                        "Unsupported design type: %s", kind);
                    db.design(end+1,:) = {string(node.UID), ...
                        string(node.TITLE), kind, string(node.ARTIFACT), document};

                case "TEST_CASE"

                    % Optional fields preserve deterministic test definitions.
                    hasSamples = isfield(node, "SAMPLES");
                    hasSeed = isfield(node, "SEED");
                    assert(hasSamples == hasSeed, ...
                        'Engineering:Requirements:IncompleteSamplingDefinition', "SAMPLES and SEED must be specified together: %s", node.UID);
                    count = 1;
                    seed = NaN;
                    if hasSamples
                        count = str2double(node.SAMPLES);
                        seed = str2double(node.SEED);
                        assert(isscalar(count) && isreal(count) && isfinite(count) && ...
                            count >= 2 && count == fix(count) && count <= flintmax, ...
                            'Engineering:Requirements:InvalidSampleCount', "Invalid Monte Carlo sample count: %s", node.UID);
                        assert(isscalar(seed) && isreal(seed) && isfinite(seed) && ...
                            seed >= 0 && seed <= 2^32-1 && seed == fix(seed), ...
                            'Engineering:Requirements:InvalidSeed', "Invalid Monte Carlo seed: %s", node.UID);
                    end
                    adapter = "configure_scenario_simulink";
                    if isfield(node,"ADAPTER")
                        adapter = string(node.ADAPTER);
                    end
                    assert(isscalar(adapter) && ~ismissing(adapter) && ...
                        strlength(adapter)>0 && all(cellfun(@isvarname,cellstr(split(adapter,'.')))), ...
                        'Engineering:Simulation:InvalidAdapter', "Invalid adapter: %s",node.UID);
                    db.tests(end+1,:) = {
                        string(node.UID), ...
                        string(node.TITLE), ...
                        string(node.PURPOSE), ...
                        string(node.MODEL), ...
                        string(node.SCENARIO), ...
                        string(node.EVALUATOR), ...
                        document, count, seed, adapter
                    };

            end

            % Import semantic parent relationships
            if isfield(node, "RELATIONS")

                relations = as_cells(node.RELATIONS);

                for j = 1:numel(relations)

                    rel = relations{j};

                    if string(rel.TYPE) == "Parent"

                        db.relations(end+1,:) = {
                            string(node.UID), ...
                            string(rel.VALUE), ...
                            string(rel.ROLE)
                        };

                    end
                end
            end

            % Support nested document nodes
            if isfield(node, "NODES")
                visit_nodes(node.NODES, document);
            end

        end
    end

end

function items = as_cells(value)

    if isempty(value)
        items = {};
    elseif iscell(value)
        items = value;
    elseif isstruct(value)
        items = arrayfun(@(x) x, value, ...
            'UniformOutput', false);
    else
        error("Unexpected JSON array format.");
    end

end
