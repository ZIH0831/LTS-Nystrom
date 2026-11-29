function shared_write_selection_file(rows, file_path)
%SHARED_WRITE_SELECTION_FILE Replace one method's selection audit workbook.

    if isempty(rows)
        error('shared_write_selection_file:Empty', 'No selection records to write.');
    end
    T = vertcat(rows{:});
    T = sortrows(T, {'R2_target','T_new','trnwin','method'});
    writetable(T, file_path, 'Sheet', 'selected_configurations', 'WriteMode', 'replacefile');
end
