%% PAIRED_TEST_LTS_VS_ALL_METHODS_MSE
% Compare LTS with every other reported method using MSE only.
%
% All comparisons are strictly paired on the available evaluation MC IDs.  The
% script checks mc_id, input_hash, and residual seed before testing.  Define
% d = MSE_comparison - MSE_LTS, so d>0 means LTS has lower MSE.
clear; clc;

root_dir=fileparts(mfilename('fullpath'));
result_root=fullfile(root_dir,'results_group4_arfirst_s04');
evaluation_dir=fullfile(result_root,'evaluation');
if ~isfolder(evaluation_dir)
    error('Evaluation directory not found: %s',evaluation_dir);
end

lts_method="LTS";
comparison_methods=["UTS","Ensemble UTS", ...
    "RFF","RFF ensemble","Noise","Noise ensemble", ...
    "RF","NN","XGBoost","CatBoost"];
allowed_methods=[lts_method,comparison_methods];

files=dir(fullfile(evaluation_dir,'MC_OOS_detail-*.xlsx'));
records=collect_records(files,evaluation_dir,allowed_methods);
methods=string({records.method});
for method=allowed_methods
    method_records=records(methods==method);
    if isempty(method_records)
        error('No evaluation scenarios found for %s.',method);
    end
    keys=string({method_records.key});
    if numel(unique(keys))~=numel(keys)
        error('Duplicate or missing evaluation scenarios for %s.',method);
    end
end

lts_records=records(methods==lts_method);
lts_keys=string({lts_records.key});
for comparison=comparison_methods
    candidates=records(methods==comparison);
    comparison_keys=string({candidates.key});
    missing=setdiff(lts_keys,comparison_keys);
    extra=setdiff(comparison_keys,lts_keys);
    if ~isempty(missing) || ~isempty(extra)
        error(['Scenario mismatch for %s. Missing against LTS: %s; ' ...
            'extra against LTS: %s.'],comparison, ...
            strjoin(missing,', '),strjoin(extra,', '));
    end
end

rows=cell(numel(lts_records)*numel(comparison_methods),1);
row_no=0;
for i=1:numel(lts_records)
    lts_record=lts_records(i);
    for method_no=1:numel(comparison_methods)
        comparison=comparison_methods(method_no);
        candidates=records(methods==comparison);
        idx=find(string({candidates.key})==string(lts_record.key));
        if numel(idx)~=1
            error('Expected one %s match for scenario %s.', ...
                comparison,lts_record.key);
        end
        row_no=row_no+1;
        rows{row_no}=compare_mse_pair( ...
            lts_record,candidates(idx),method_no);
    end
end

T=vertcat(rows{:});
T=sortrows(T,{'T_new','trnwin','method_order'});
expected_rows=numel(lts_records)*numel(comparison_methods);
assert(height(T)==expected_rows, ...
    'Expected %d paired MSE tests; found %d.',expected_rows,height(T));

method_summary=summarize_by_method(T,comparison_methods);
display_table=make_display(T);
display_summary=make_summary_display(method_summary);
source_table=table(string({records.method})',string({records.key})', ...
    string({records.name})',string({records.path})', ...
    'VariableNames',{'method','key','file_name','path'});
source_table=sortrows(source_table,{'method','key'});

output_file=fullfile(result_root,'paired_test_LTS_vs_all_methods_MSE.xlsx');
writetable(display_table,output_file,'Sheet','Display_8dp', ...
    'WriteMode','replacefile');
writetable(T,output_file,'Sheet','full_precision', ...
    'WriteMode','overwritesheet');
writetable(display_summary,output_file,'Sheet','method_summary', ...
    'WriteMode','overwritesheet');
writetable(method_summary,output_file,'Sheet','method_summary_full', ...
    'WriteMode','overwritesheet');
writetable(source_table,output_file,'Sheet','source_files', ...
    'WriteMode','overwritesheet');

fprintf(['LTS-VS-ALL MSE TEST COMPLETE: %d paired tests ' ...
    '(%d scenarios x %d methods).\n'],height(T),numel(lts_records), ...
    numel(comparison_methods));
fprintf('Saved: %s\n',output_file);

function records=collect_records(files,folder,allowed_methods)
records=struct('path',{},'name',{},'method',{},'key',{},'params',{});
for i=1:numel(files)
    path=fullfile(folder,files(i).name);
    try
        P=readtable(path,'Sheet','Parameters','TextType','string');
    catch ME
        warning('Skipping unreadable workbook %s: %s',files(i).name,ME.message);
        continue
    end
    if height(P)~=1 || ~ismember('method',P.Properties.VariableNames)
        continue
    end
    method=string(P.method(1));
    if ~ismember(method,allowed_methods),continue,end

    assert_parameter(P,'phase',"evaluation");
    assert_parameter(P,'selection_status',"pilot_MSE_min");
    assert_parameter(P,'dgp_name',"arfirst_kappa_snr");
    assert_parameter(P,'residual_sampling', ...
        "circular_block_bootstrap_block54");
    if method=="LTS"
        assert_parameter(P,'global_mode',"zscore_fixed_gamma24_sqrt_m");
    else
        assert_parameter(P,'global_mode',"not_applicable");
    end

    q=parameter_number(P,'q');
    r2=parameter_number(P,'R2_target');
    sigma=parameter_number(P,'sigma_eps');
    n=parameter_number(P,'T_new');
    trnwin=parameter_number(P,'trnwin');
    stride=parameter_number(P,'stride');
    dgp_name=string(P.dgp_name(1));
    key=sprintf(['dgp=%s|q=%.12g|R2=%.12g|sigma=%.12g|' ...
        'T=%d|w=%d|stride=%d'],char(dgp_name),q,r2,sigma,n,trnwin,stride);
    record.path=path;
    record.name=files(i).name;
    record.method=char(method);
    record.key=key;
    record.params=P;
    records(end+1)=record; %#ok<AGROW>
end
end

function row=compare_mse_pair(lts_record,comparison_record,method_order)
G=read_mse_detail(lts_record);
C=read_mse_detail(comparison_record);
G=sortrows(G,{'mc','mc_id'});
C=sortrows(C,{'mc','mc_id'});
n=height(G);
expected_mc=(1:n)';
if n<2 || height(C)~=n || n~=parameter_number(lts_record.params,'nMC') || ...
        n~=parameter_number(comparison_record.params,'nMC') || ...
        ~isequal(G.mc,expected_mc) || ~isequal(C.mc,expected_mc) || ...
        numel(unique(G.mc_id))~=n || numel(unique(C.mc_id))~=n
    error('Evaluation details must contain matching, unique MC draws and agree with metadata.');
end
if ~isequal(G.mc,C.mc) || ~isequal(G.mc_id,C.mc_id) || ...
        ~isequal(string(G.input_hash),string(C.input_hash)) || ...
        ~isequal(G.seed_mc,C.seed_mc)
    error('Input pairing mismatch: %s vs %s.', ...
        lts_record.name,comparison_record.name);
end

lts_mse=double(G.MSE);
comparison_mse=double(C.MSE);
d=comparison_mse-lts_mse;
if numel(d)~=n || any(~isfinite(d)) || ...
        any(~isfinite(lts_mse)) || any(~isfinite(comparison_mse))
    error('MSE comparison does not contain the expected finite paired observations.');
end

[~,p_two,ci,stats]=ttest(d,0,'Alpha',.05,'Tail','both');
[~,p_lts_better]=ttest(d,0,'Alpha',.05,'Tail','right');
n_win=sum(d>0);n_loss=sum(d<0);n_tie=sum(d==0);n_non=n_win+n_loss;
if n_non>0
    win_rate=n_win/n_non;
    sign_p=sign_right_tail(n_win,n_loss);
else
    win_rate=NaN;sign_p=NaN;
end
mean_lts=mean(lts_mse);
mean_comparison=mean(comparison_mse);
mean_diff=mean(d);
if mean_comparison~=0
    relative_improvement=mean_diff/mean_comparison;
else
    relative_improvement=NaN;
end

pg=lts_record.params;pc=comparison_record.params;
row=table(method_order,"LTS_vs_"+string(comparison_record.method), ...
    string(comparison_record.method),"MSE",string(pg.dgp_name(1)), ...
    string(pg.residual_sampling(1)),string(pg.global_mode(1)), ...
    parameter_number(pg,'q'),parameter_number(pg,'R2_target'), ...
    parameter_number(pg,'sigma_eps'),parameter_number(pg,'T_new'), ...
    parameter_number(pg,'trnwin'),parameter_number(pg,'stride'),n, ...
    parameter_or_nan(pg,'selected_P'),parameter_or_nan(pg,'selected_lambda'), ...
    parameter_or_nan(pc,'selected_P'),parameter_or_nan(pc,'selected_lambda'), ...
    mean_lts,mean_comparison,mean_diff,std(d,0),std(d,0)/sqrt(n), ...
    relative_improvement,n_win,n_loss,n_tie,win_rate,stats.tstat,stats.df, ...
    p_two,p_lts_better,ci(1),ci(2),sign_p, ...
    mean_diff>0 && p_lts_better<.05, ...
    "comparison MSE - LTS MSE",string(lts_record.name), ...
    string(comparison_record.name), ...
    'VariableNames',{'method_order','comparison','comparison_method','metric', ...
    'dgp_name','residual_sampling','global_mode','q','R2_target','sigma_eps', ...
    'T_new','trnwin','stride','n_pairs','P_LTS','lambda_LTS', ...
    'P_comparison','lambda_comparison','MSE_LTS_mean', ...
    'MSE_comparison_mean','mean_diff','std_diff','se_diff', ...
    'relative_MSE_improvement','n_win','n_loss','n_tie','win_rate', ...
    't_stat','df','p_value_two_sided','p_value_LTS_better','CI_low', ...
    'CI_high','sign_test_pvalue_LTS_better','LTS_better_5pct', ...
    'diff_definition','LTS_source','comparison_source'});
end

function D=read_mse_detail(record)
D=readtable(record.path,'Sheet','MC_detail','TextType','string');
required={'mc','mc_id','seed_mc','input_hash','MSE','method','phase', ...
    'dgp_name','residual_sampling','global_mode'};
missing=setdiff(required,D.Properties.VariableNames);
if ~isempty(missing)
    error('Detail %s is missing: %s',record.name,strjoin(missing,', '));
end
if any(string(D.method)~=string(record.method)) || ...
        any(string(D.phase)~="evaluation")
    error('Method/phase metadata mismatch in %s.',record.name);
end
P=record.params;
if any(string(D.dgp_name)~=string(P.dgp_name(1))) || ...
        any(string(D.residual_sampling)~=string(P.residual_sampling(1))) || ...
        any(string(D.global_mode)~=string(P.global_mode(1)))
    error('DGP metadata differs from Parameters in %s.',record.name);
end

summary_path=strrep(record.path,'MC_OOS_detail-','MC_OOS_summary-');
if ~isfile(summary_path),error('Missing summary workbook: %s',summary_path);end
S=readtable(summary_path,'Sheet','OOS');
if height(S)~=1 || ~all(ismember({'MSE_mean','MSE_std'}, ...
        S.Properties.VariableNames))
    error('Invalid evaluation summary: %s',summary_path);
end
tolerance_mean=1e-10*max(1,abs(S.MSE_mean(1)));
tolerance_std=1e-10*max(1,abs(S.MSE_std(1)));
if abs(mean(D.MSE)-S.MSE_mean(1))>tolerance_mean || ...
        abs(std(D.MSE,0)-S.MSE_std(1))>tolerance_std
    error('MSE summary/detail mismatch in %s.',record.name);
end
end

function summary=summarize_by_method(T,comparison_methods)
rows=cell(numel(comparison_methods),1);
for i=1:numel(comparison_methods)
    method=comparison_methods(i);
    U=T(T.comparison_method==method,:);
    rows{i}=table(i,method,height(U),sum(U.mean_diff>0), ...
        sum(U.LTS_better_5pct),sum(U.sign_test_pvalue_LTS_better<.05), ...
        all(U.mean_diff>0),min(U.mean_diff),mean(U.mean_diff), ...
        mean(U.relative_MSE_improvement),mean(U.win_rate), ...
        'VariableNames',{'method_order','comparison_method','n_cells', ...
        'positive_cells','paired_t_significant_cells','sign_significant_cells', ...
        'all_cells_positive','worst_mean_diff','average_mean_diff', ...
        'average_relative_MSE_improvement','average_win_rate'});
end
summary=vertcat(rows{:});
end

function assert_parameter(P,name,expected)
if ~ismember(name,P.Properties.VariableNames)
    error('Parameters sheet is missing %s.',name);
end
actual=P.(name)(1);
if isstring(expected)
    ok=string(actual)==expected;
else
    ok=isequal(double(actual),double(expected));
end
if ~ok,error('Unexpected Parameters.%s.',name);end
end

function value=parameter_number(P,name)
if ~ismember(name,P.Properties.VariableNames)
    error('Parameters sheet is missing %s.',name);
end
value=double(P.(name)(1));
end

function value=parameter_or_nan(P,name)
if ismember(name,P.Properties.VariableNames)
    value=double(P.(name)(1));
else
    value=NaN;
end
end

function p=sign_right_tail(n_win,n_loss)
n=n_win+n_loss;
k=n_win:n;
log_terms=gammaln(n+1)-gammaln(k+1)-gammaln(n-k+1)-n*log(2);
p=min(1,sum(exp(log_terms)));
end

function D=make_display(T)
D=T;
numeric={'P_LTS','lambda_LTS','P_comparison','lambda_comparison', ...
    'MSE_LTS_mean','MSE_comparison_mean','mean_diff','std_diff','se_diff', ...
    'relative_MSE_improvement','win_rate','t_stat','CI_low','CI_high'};
for k=1:numel(numeric),D.(numeric{k})=round(D.(numeric{k}),8);end
D.p_value_two_sided=format_p(T.p_value_two_sided);
D.p_value_LTS_better=format_p(T.p_value_LTS_better);
D.sign_test_pvalue_LTS_better= ...
    format_p(T.sign_test_pvalue_LTS_better);
end

function D=make_summary_display(T)
D=T;
numeric={'worst_mean_diff','average_mean_diff', ...
    'average_relative_MSE_improvement','average_win_rate'};
for k=1:numel(numeric),D.(numeric{k})=round(D.(numeric{k}),8);end
end

function out=format_p(x)
out=strings(size(x));
for i=1:numel(x)
    if isnan(x(i)),out(i)="NaN";
    elseif x(i)<1e-8,out(i)="<0.00000001";
    else,out(i)=compose('%.8f',x(i));
    end
end
end
