%% PAIRED_TEST_LTS_VS_UTS
% Uses pilot-selected configurations and matching evaluation MC draws.
% It never reselects P/lambda from evaluation means.
clear; clc;

root_dir=fileparts(mfilename('fullpath'));
evaluation_dir=fullfile(root_dir,'results_group4_arfirst_s04','evaluation');
if ~isfolder(evaluation_dir)
    error('Evaluation directory not found. Run CV_LTS.m and CV_UTS.m first.');
end
files=dir(fullfile(evaluation_dir,'MC_OOS_detail-*.xlsx'));
records=collect_records(files,evaluation_dir);
methods=string({records.method});
required_methods=["LTS","UTS","Ensemble UTS"];
for method=required_methods
    method_records=records(methods==method);
    if isempty(method_records)
        error('No evaluation detail files found for %s.',method);
    end
    keys=string({method_records.key});
    if numel(unique(keys))~=numel(keys)
        error('Duplicate evaluation scenario found for %s.',method);
    end
end

rows={};
lts_records=records(methods=="LTS");
lts_keys=string({lts_records.key});
for comparison=["UTS","Ensemble UTS"]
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
for i=1:numel(lts_records)
    g=lts_records(i);
    for comparison=["UTS","Ensemble UTS"]
        candidates=records(methods==comparison);
        idx=find(arrayfun(@(x) strcmp(x.key,g.key),candidates));
        if numel(idx)~=1
            error('Expected one %s match for scenario %s.',comparison,g.key);
        end
        rows=[rows,compare_pair(g,candidates(idx))]; %#ok<AGROW>
    end
end
T=vertcat(rows{:});
T=sortrows(T,{'trnwin','R2_target','T_new','comparison','metric'});
expected_rows=numel(lts_records)*2*4;
if height(T)~=expected_rows
    error('Expected %d paired-test rows; found %d.',expected_rows,height(T));
end

display=make_display(T);
output_file=fullfile(root_dir,'results_group4_arfirst_s04', ...
    'paired_test_LTS_vs_UTS.xlsx');
writetable(display,output_file,'Sheet','Display_8dp','WriteMode','replacefile');
writetable(T,output_file,'Sheet','paired_tests_full_precision','WriteMode','overwritesheet');
fprintf('Paired tests saved: %s\n',output_file);

function records=collect_records(files,folder)
    records=struct('path',{},'name',{},'method',{},'key',{},'params',{});
    for i=1:numel(files)
        path=fullfile(folder,files(i).name);
        try
            P=readtable(path,'Sheet','Parameters','TextType','string');
        catch
            continue;
        end
        if height(P)~=1 || ~ismember('method',P.Properties.VariableNames)
            continue;
        end
        method=string(P.method(1));
        if ~ismember(method,["LTS","UTS","Ensemble UTS"])
            continue;
        end
        assert_parameter(P,'phase',"evaluation");
        assert_parameter(P,'selection_status',"pilot_MSE_min");
        assert_parameter(P,'dgp_name',"arfirst_kappa_snr");
        assert_parameter(P,'residual_sampling',"circular_block_bootstrap_block54");
        if method=="LTS"
            assert_parameter(P,'global_mode',"zscore_fixed_gamma24_sqrt_m");
        else
            assert_parameter(P,'global_mode',"not_applicable");
        end
        key=sprintf(['dgp=%s|q=%.12g|R2=%.12g|sigma=%.12g|' ...
            'T=%d|w=%d|stride=%d'],char(P.dgp_name),P.q,P.R2_target, ...
            P.sigma_eps,P.T_new,P.trnwin,P.stride);
        record.path=path;record.name=files(i).name;record.method=char(method);
        record.key=key;record.params=P;records(end+1)=record; %#ok<AGROW>
    end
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

function rows=compare_pair(lts_record,comparison_record)
    G=read_selected_detail(lts_record);
    C=read_selected_detail(comparison_record);
    G=sortrows(G,{'mc','mc_id'});C=sortrows(C,{'mc','mc_id'});
    n=height(G);
    if n<2 || height(C)~=n || n~=lts_record.params.nMC || ...
            n~=comparison_record.params.nMC || ...
            ~isequal(G.mc,(1:n)') || ~isequal(C.mc,(1:n)') || ...
            numel(unique(G.mc_id))~=n || numel(unique(C.mc_id))~=n
        error('Evaluation details must contain matching, unique MC draws and agree with metadata.');
    end
    if ~isequal(G.mc,C.mc) || ~isequal(G.mc_id,C.mc_id) || ...
            ~isequal(string(G.input_hash),string(C.input_hash)) || ...
            ~isequal(G.seed_mc,C.seed_mc)
        error('Input pairing mismatch: %s vs %s.',lts_record.name,comparison_record.name);
    end
    pg=lts_record.params;pc=comparison_record.params;
    names={"MSE","R2","R2_step2","SR"};rows=cell(1,numel(names));
    for k=1:numel(names)
        metric=names{k};gv=G.(metric);cv=C.(metric);
        if metric=="MSE"
            d=cv-gv;definition="comparison - LTS";
        else
            d=gv-cv;definition="LTS - comparison";
        end
        if numel(d)~=n || any(~isfinite(d))
            error('Metric %s does not contain the expected finite paired differences.',metric);
        end
        rows{k}=test_row(pg,pc,comparison_record.method,metric,d,definition);
    end
end

function D=read_selected_detail(record)
    D=readtable(record.path,'Sheet','MC_detail','TextType','string');
    required={'mc','mc_id','seed_mc','input_hash','P','lambda','MSE','R2', ...
        'R2_step2','SR','dgp_name','residual_sampling','global_mode'};
    missing=setdiff(required,D.Properties.VariableNames);
    if ~isempty(missing),error('Detail missing: %s',strjoin(missing,', '));end
    if height(unique(D(:,{'P','lambda'})))~=1
        error('Evaluation detail must contain only the pilot-selected configuration: %s',record.name);
    end
    P=record.params;
    if any(string(D.dgp_name)~=string(P.dgp_name)) || ...
            any(string(D.residual_sampling)~=string(P.residual_sampling)) || ...
            any(string(D.global_mode)~=string(P.global_mode))
        error('Detail DGP metadata differs from Parameters: %s',record.name);
    end
    if D.P(1)~=P.selected_P || abs(log10(D.lambda(1))-log10(P.selected_lambda))>1e-12
        error('Detail configuration differs from pilot selection: %s',record.name);
    end
    summary_path=strrep(record.path,'MC_OOS_detail-','MC_OOS_summary-');
    S=readtable(summary_path,'Sheet','OOS');
    if height(S)~=1,error('Evaluation summary must have one row: %s',record.name);end
    metrics={'MSE','R2','R2_step2','SR'};
    for k=1:numel(metrics)
        metric=metrics{k};mean_name=[metric,'_mean'];std_name=[metric,'_std'];
        tolerance_mean=1e-10*max(1,abs(S.(mean_name)));
        tolerance_std=1e-10*max(1,abs(S.(std_name)));
        if abs(mean(D.(metric))-S.(mean_name))>tolerance_mean || ...
                abs(std(D.(metric),0)-S.(std_name))>tolerance_std
            error('Evaluation summary/detail %s mismatch: %s',metric,record.name);
        end
    end
end

function T=test_row(pg,pc,comparison,metric,d,definition)
    nwin=sum(d>0);nloss=sum(d<0);ntie=sum(d==0);nnon=nwin+nloss;
    if nnon>0
        winrate=nwin/nnon;signp=sign_right_tail(nwin,nloss);
    else
        winrate=NaN;signp=NaN;
    end
    [~,p,ci,stats]=ttest(d,0,'Alpha',0.05);
    T=table("LTS_vs_"+string(comparison),metric,string(pg.dgp_name), ...
        string(pg.residual_sampling),string(pg.global_mode),pg.q,pg.R2_target, ...
        pg.sigma_eps,pg.T_new,pg.trnwin,pg.stride,numel(d),pg.selected_P, ...
        pg.selected_lambda,pc.selected_P,pc.selected_lambda,nwin,nloss,ntie, ...
        winrate,mean(d),std(d,0),stats.tstat,stats.df,p,ci(1),ci(2),signp,definition, ...
        'VariableNames',{'comparison','metric','dgp_name','residual_sampling', ...
        'global_mode','q','R2_target','sigma_eps','T_new','trnwin','stride', ...
        'n_pairs','P_LTS','lambda_LTS','P_comparison', ...
        'lambda_comparison','n_win','n_loss','n_tie','win_rate','mean_diff', ...
        'std_diff','t_stat','df','p_value_ttest','CI_low','CI_high', ...
        'sign_test_pvalue','diff_definition'});
end

function p=sign_right_tail(nwin,nloss)
    n=nwin+nloss;k=nwin:n;
    log_terms=gammaln(n+1)-gammaln(k+1)-gammaln(n-k+1)-n*log(2);
    p=min(1,sum(exp(log_terms)));
end

function D=make_display(T)
    D=T;
    numeric={'q','R2_target','sigma_eps','lambda_LTS','lambda_comparison', ...
        'win_rate','mean_diff','std_diff','t_stat','CI_low','CI_high'};
    for k=1:numel(numeric),D.(numeric{k})=round(D.(numeric{k}),8);end
    D.p_value_ttest=format_p(T.p_value_ttest);
    D.sign_test_pvalue=format_p(T.sign_test_pvalue);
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
