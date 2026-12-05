function filename = export_verification_report(db, results, rvm, coverage, summary, filename)
%EXPORT_VERIFICATION_REPORT Export the current campaign, never edit SDoc.
    if nargin < 6
        project = currentProject;
        filename = fullfile(project.RootFolder, "generated", ...
            "verification", "Verification_Report.xlsx");
    end
    folder = fileparts(filename);
    if ~isfolder(folder)
        mkdir(folder);
    end

    % Write a fresh workbook first so deleted rows/sheets never survive.
    temporary = string(tempname(folder)) + ".xlsx";
    cleanup = onCleanup(@() remove_temporary(temporary));
    writetable(summary, temporary, Sheet="Summary", UseExcel=false);
    writetable(coverage, temporary, Sheet="Coverage", UseExcel=false);
    writetable(rvm, temporary, Sheet="RVM", UseExcel=false);
    writetable(results, temporary, Sheet="Results", UseExcel=false);
    writetable(db.requirements, temporary, Sheet="Requirements", UseExcel=false);
    writetable(db.criteria, temporary, Sheet="Criteria", UseExcel=false);
    writetable(db.tests, temporary, Sheet="TestCases", UseExcel=false);
    writetable(db.relations, temporary, Sheet="Traceability", UseExcel=false);
    [ok, message] = movefile(temporary, filename, 'f');
    assert(ok, "Could not replace verification report: %s", message);
end

function remove_temporary(filename)
    if isfile(filename)
        delete(filename);
    end
end
