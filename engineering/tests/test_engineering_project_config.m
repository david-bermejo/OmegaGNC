function tests = test_engineering_project_config
    tests = functiontests(localfunctions);
end

function testCurrentProject(testCase)
    cfg = engineering_project_config();
    project = currentProject;
    if ispc
        verifyTrue(testCase,strcmpi(cfg.root,project.RootFolder));
    else
        verifyEqual(testCase,string(cfg.root),string(project.RootFolder));
    end
    verifyEqual(testCase,cfg.schema_version,1);
    verifyTrue(testCase,isfile(cfg.python));
    verifyTrue(testCase,isfile(fullfile(cfg.tools,'engineering_config.py')));
    verifyEqual(testCase,string(cfg.framework_version),"0.1.0");
end

function testCustomProject(testCase)
    cfg = engineering_project_config();
    folder = string(tempname);
    mkdir(folder);
    cleanup = onCleanup(@() rmdir(folder,'s')); %#ok<NASGU>
    old = getenv('ENGINEERING_PYTHON');
    restore = onCleanup(@() setenv('ENGINEERING_PYTHON',old)); %#ok<NASGU>
    setenv('ENGINEERING_PYTHON',cfg.python);
    write_config(folder,sprintf('schema_version=1\n[project]\nname="Thermal"\n[paths]\nrequirements="spec"\nartifacts="out data"\n'));
    actual = engineering_project_config(folder);
    verifyEqual(testCase,string(actual.name),"Thermal");
    verifyEqual(testCase,string(actual.tools),string(cfg.tools));
    verifyEqual(testCase,string(actual.artifacts),fullfile(string(actual.root),"out data"));
    write_config(folder,sprintf('schema_version=2\n'));
    verifyError(testCase,@() engineering_project_config(folder),'Engineering:InvalidProjectConfiguration');
end

function write_config(folder,text)
    fid=fopen(fullfile(folder,'engineering.toml'),'w','n','UTF-8');
    assert(fid>=0);
    closeFile=onCleanup(@() fclose(fid)); %#ok<NASGU>
    fprintf(fid,'%s',text);
end
