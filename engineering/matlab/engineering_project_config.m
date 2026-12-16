function cfg = engineering_project_config(root)
%ENGINEERING_PROJECT_CONFIG Resolve a versioned project configuration.
% The bootstrap interpreter is selected outside TOML to avoid circular setup.
% No persistent cache: edits are visible on the next operation.
    if nargin < 1
        project = currentProject;
        root = string(project.RootFolder);
    end
    root = string(root);
    python = string(getenv('ENGINEERING_PYTHON'));
    if strlength(python)==0
        if ispc
            python = fullfile(root,'.venv','Scripts','python.exe');
        else
            python = fullfile(root,'.venv','bin','python');
        end
    else
        if ispc
            absolute = ~isempty(regexp(char(python),'^(?:[A-Za-z]:[\\/]|\\\\)','once'));
        else
            absolute = startsWith(python,"/");
        end
        assert(absolute,'Engineering:InvalidPython','ENGINEERING_PYTHON must be an absolute executable path.');
    end
    framework = fileparts(fileparts(mfilename('fullpath')));
    script = fullfile(framework,'tools','engineering_config.py');
    assert(isfile(python) && isfile(script),'Engineering:ConfigurationToolMissing', ...
        'Python 3.11+ or the configuration resolver was not found. Set ENGINEERING_PYTHON if needed.');
    % Guard the bootstrap command before the Python resolver can validate paths.
    for value = [root,python,string(script)]
        if ispc
            forbidden = [char(34),'%!'];
        else
            forbidden = [char(34),'$`',char(92)];
        end
        assert(~any(ismember(char(value),[forbidden,char(10),char(13)])), ...
            'Engineering:InvalidPath','Unsupported shell characters in path.');
    end
    [status,output] = system(sprintf('"%s" "%s" "%s"',python,script,root));
    assert(status==0,'Engineering:InvalidProjectConfiguration','%s',output);
    cfg = jsondecode(output);
    assert(cfg.schema_version==1,'Engineering:InvalidProjectConfiguration','Unsupported resolved configuration.');
    % Use the interpreter that actually launched the resolver; do not resolve
    % symlinks out of a virtual environment.
    cfg.python = char(python);
    cfg.framework_version = strtrim(fileread(fullfile(framework,'VERSION')));
end
