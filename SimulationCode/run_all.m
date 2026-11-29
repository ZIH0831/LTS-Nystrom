function run_all()
%RUN_ALL Run every enabled method, paired tests, and the Python ranking.
% Each CV script executes in the base workspace so its leading CLEAR does not
% erase this runner's state.

    root=fileparts(mfilename('fullpath'));
    static_check();
    preflight_check();
    scripts={"CV_LTS.m","CV_UTS.m","CV_rff.m","CV_noise.m", ...
        "CV_rf.m","CV_nn.m","CV_xgboost.m","CV_catboost.m", ...
        "paired_test_LTS_vs_UTS.m"};
    for k=1:numel(scripts)
        path=fullfile(root,scripts{k});
        fprintf('\n===== Running %s =====\n',scripts{k});
        command=sprintf('run(''%s'')',strrep(path,'''',''''''));
        evalin('base',command);
    end

    local_python=fullfile(root,'.venv','bin','python3');
    if isfile(local_python)
        python_exe=local_python;
    else
        pe=pyenv;python_exe=char(pe.Executable);
    end
    summary_script=fullfile(root,'summarize_all_methods.py');
    command=sprintf('"%s" "%s"',python_exe,summary_script);
    [status,output]=system(command);
    fprintf('%s',output);
    if status~=0,error('summarize_all_methods.py failed with status %d.',status);end
    fprintf('\nAll methods, paired tests, and rankings are complete.\n');
end
