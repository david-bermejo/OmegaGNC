function [status, location, detail] = resolve_design_element(element, root)
%RESOLVE_DESIGN_ELEMENT Resolve a declared design identity against saved SLX.
% The project-relative model path and block UID (Tag) form the locator.
    status = "ERROR";
    location = "";
    detail = "";
    try
        artifact = string(element.artifact);
        parts = split(artifact, "/");
        assert(strlength(artifact) > 0 && ...
            ~any(contains(artifact, ["\", ":"])) && ...
            ~any(ismember(parts, ["", ".", ".."])), ...
            "Expected a project-relative artifact path using forward slashes.");
        file = fullfile(root, artifact);
        [~, model, ext] = fileparts(file);
        assert(strcmpi(ext, ".slx"), "Expected an SLX model artifact.");
        if ~isfile(file)
            status = "MISSING_ARTIFACT";
            detail = "Model file not found.";
            return
        end
        [ok, expected] = fileattrib(file);
        assert(ok, "Unable to resolve artifact path.");
        if ~bdIsLoaded(model)
            load_system(file);
        end
        [ok, actual] = fileattrib(get_param(model, "FileName"));
        assert(ok, "Unable to resolve loaded model path.");
        if ispc
            same = strcmpi(expected.Name, actual.Name);
        else
            same = strcmp(expected.Name, actual.Name);
        end
        assert(same, "A different model with the same name is loaded.");
        assert(strcmp(get_param(model, "Dirty"), "off"), ...
            "Save the model before resolving design links.");
        if element.type == "SimulinkModel"
            location = string(model);
        elseif element.type == "SimulinkBlock"
            blocks = find_system(char(model), ...
                'LookUnderMasks', 'all', 'FollowLinks', 'off', ...
                'MatchFilter', @Simulink.match.allVariants, ...
                'Type', 'block', 'Tag', char(element.design_id));
            if isempty(blocks)
                status = "MISSING_TAG";
                detail = "No block with this Tag in the declared model.";
                return
            elseif numel(blocks) ~= 1
                status = "DUPLICATE_TAG";
                detail = strjoin(string(blocks(:)), "; ");
                return
            end
            location = string(blocks{1});
        else
            error("Unsupported design type: %s", element.type);
        end
        status = "RESOLVED";
    catch ME
        detail = string(ME.message);
    end
end
