function assert_saved_configuration()
%ASSERT_SAVED_CONFIGURATION Do not silently use unsaved Simulink sources.
    models = find_system(Type="block_diagram");
    for i = 1:numel(models)
        model = models{i};
        assert(~strcmp(get_param(model, "Dirty"), "on"), ...
            "Save or discard changes to model/library %s before verification.", model);
    end
    paths = Simulink.data.dictionary.getOpenDictionaryPaths;
    for i = 1:numel(paths)
        dd = Simulink.data.dictionary.open(paths{i});
        assert(~dd.HasUnsavedChanges, ...
            "Save or discard dictionary changes before verification: %s", paths{i});
    end
end
