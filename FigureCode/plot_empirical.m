%% Plot empirical MSE and annualized Sharpe ratios.
% Run this script from FigureCode. Paths are relative to this file's location.
% Complete the requested ApplicationCode step1 and step2 runs before plotting.
% The original four-market layout requires step2 results for all four markets.
figure_dir = fileparts(mfilename('fullpath'));
application_dir = fullfile(fileparts(figure_dir), 'ApplicationCode');
save_path = fullfile(figure_dir, 'figures');
if ~isfolder(save_path), mkdir(save_path); end

index_list = ["GY", "NKY225", "SBF250", "TSX300"]; % Original panel order.
trnwin_list = [60,120];
time_series_sampling_list = [2];
metrics = {'MSE', 'SR_sqrt'};
output_files = {'fig1a.pdf', 'fig1b.pdf'; 'fig2a.pdf', 'fig2b.pdf'};
rows_N = [5,6,7,9];
maxP_rff = 12000;
x_labels = {'10^{-6}', '10^{-5}', '10^{-4}', '10^{-3}', '10^{-2}', ...
            '10^{-1}', '10^{0}', '10^{1}', '10^{2}', '10^{3}'};

rff_color = [0.0, 0.3, 0.6];
nystrom_color_modified = [0.6350, 0.0780, 0.1840];
nystrom_random_color= [1, 0.647, 0];
noise_color = [0.4660, 0.6740, 0.1880];
CATB_color = [1.0, 0.4, 0.7];
XGB_color= [0.4940, 0.1840, 0.5560];
RF_color = [0.3010, 0.7450, 0.9330];
NN_color = [1.0, 0.85, 0.0];

for time_series_sampling = time_series_sampling_list
    for window_number = 1:length(trnwin_list)
        trnwin = trnwin_list(window_number);
        combined_figures = gobjects(length(metrics), 1);
        for i = 1:length(metrics)
            combined_figures(i) = figure('Visible', 'off', ...
                'Units', 'pixels', 'Position', [100, 100, 1400, 1000]);
        end
        for d = 1:length(index_list)
            index = index_list{d};
            country = get_country(index);
            data_struct = load_market_results(application_dir, index, trnwin, ...
                time_series_sampling, maxP_rff);
            dataset_names = fieldnames(data_struct);
            for i = 1:length(metrics)
                metric = metrics{i};
                if strcmp(metric, 'MSE')
                    extreme = @min;
                    sort_direction = 'ascend';
                    metric_label = 'MSE';
                else
                    extreme = @max;
                    sort_direction = 'descend';
                    metric_label = 'SR';
                end
                % Rank methods and select rows exactly as in the separate plots.
                method_values = containers.Map;

                for j = 1:length(dataset_names)
                    var_name = dataset_names{j};
                    data = data_struct.(var_name).(metric);
                    if contains(var_name, 'M1_global')
                        val = extreme(data(rows_N, :), [], 'all');
                        method_values('Nystrom-Lev') = val;

                    elseif contains(var_name, 'M1_random')
                        val = extreme(data(rows_N, :), [], 'all');
                        method_values('Nystrom-Random') = val;

                    elseif contains(var_name, 'M2_random')
                        val = extreme(data(rows_N, :), [], 'all');
                        method_values('Ensemble-Nystrom-Random') = val;

                    elseif contains(var_name, 'M1_RFF')
                        val = extreme(data(end, :), [], 'all');
                        method_values('RFF') = val;

                    elseif contains(var_name, 'M2_RFF')
                        val = extreme(data(end, :), [], 'all');
                        method_values('Ensemble-RFF') = val;

                    elseif contains(var_name, 'M1_Noise')
                        rows_M = [1,2,3];
                        val = extreme(data(rows_M, :), [], 'all');
                        method_values('Noise') = val;

                    elseif contains(var_name, 'M2_Noise')
                        rows_M = [1,2,3];
                        val = extreme(data(rows_M, :), [], 'all');
                        method_values('Ensemble-Noise') = val;

                    elseif contains(var_name, 'more')
                        method_values('RF')   = extreme(data(1, :));
                        method_values('CATB') = extreme(data(2, :));
                        method_values('XGB')  = extreme(data(3, :));
                        method_values('NN')   = extreme(data(4, :));
                        continue;

                    else
                        method_values(var_name) = -inf;
                    end
                end

                all_keys = keys(method_values);
                all_vals = cell2mat(values(method_values));
                [~, sort_idx] = sort(all_vals, sort_direction);
                top_names = all_keys(sort_idx(1:min(6, length(sort_idx))));

                source_figure = figure('Visible', 'off');
                set(gcf, 'Position', [100, 100, 700, 500]);

                for j = 1:length(dataset_names)
                    var_name = dataset_names{j};
                    method_key = '';

                    if contains(var_name, 'M1_global')
                        method_key = 'Nystrom-Lev';
                    elseif contains(var_name, 'M1_random')
                        method_key = 'Nystrom-Random';
                    elseif contains(var_name, 'M2_random')
                        method_key = 'Ensemble-Nystrom-Random';
                    elseif contains(var_name, 'M1_RFF')
                        method_key = 'RFF';
                    elseif contains(var_name, 'M2_RFF')
                        method_key = 'Ensemble-RFF';
                    elseif contains(var_name, 'M1_Noise')
                        method_key = 'Noise';
                    elseif contains(var_name, 'M2_Noise')
                        method_key = 'Ensemble-Noise';
                    elseif contains(var_name, 'more')
                        method_key = 'more';
                    else
                        continue;
                    end

                    if ~ismember(method_key, top_names)   && ~strcmp(method_key, 'more')
                        continue;
                    end

                    if contains(var_name, 'global')
                        [~, idx_N_best] = extreme(extreme(data_struct.(var_name).(metric)(rows_N, :), [], 2));
                        N = rows_N(idx_N_best);
                        data_row = data_struct.(var_name).(metric)(N, :);
                        linestyle = '-'; if contains(var_name, 'M2'), linestyle = '--'; end
                        plot(1:length(x_labels), data_row(2:11), linestyle, 'LineWidth', 2.5, 'Color', nystrom_color_modified, 'HandleVisibility', 'off'); hold on;
                    elseif contains(var_name, 'random')
                        [~, idx_N_best] = extreme(extreme(data_struct.(var_name).(metric)(rows_N, :), [], 2));
                        N = rows_N(idx_N_best);
                        data_row = data_struct.(var_name).(metric)(N, :);
                        linestyle = '-'; if contains(var_name, 'M2'), linestyle = '--'; end
                        plot(1:length(x_labels), data_row(2:11), linestyle, 'LineWidth', 2.5, 'Color', nystrom_random_color, 'HandleVisibility', 'off'); hold on;
                    elseif contains(var_name, 'RFF')
                        data_row = data_struct.(var_name).(metric)(end, :);
                        linestyle = '-'; if contains(var_name, 'M2'), linestyle = '--'; end
                        plot(1:length(x_labels), data_row(2:11), linestyle, 'LineWidth', 2.5, 'Color', rff_color, 'HandleVisibility', 'off'); hold on;

                    elseif contains(var_name, 'Noise')
                        rows_M = [1,2,3];
                        [~, idx_M_best] = extreme(extreme(data_struct.(var_name).(metric)(rows_M, :), [], 2));
                        M = rows_M(idx_M_best);
                        data_row = data_struct.(var_name).(metric)(M, :);
                        linestyle = '-'; if contains(var_name, 'M2'), linestyle = '--'; end
                        plot(1:length(x_labels), data_row(2:11), linestyle, 'LineWidth', 2.5, 'Color', noise_color, 'HandleVisibility', 'off'); hold on;

                    elseif contains(var_name, 'more')
                        data = data_struct.(var_name).(metric);
                        if ismember('RF', top_names)
                            plot(1:length(x_labels), repmat(data(1,:), 1, 10), '-', 'LineWidth', 2.5, 'Color', RF_color, 'HandleVisibility', 'off'); hold on;
                        end
                        if ismember('CATB', top_names)
                            plot(1:length(x_labels), repmat(data(2,:), 1, 10), '-', 'LineWidth', 2.5, 'Color', CATB_color, 'HandleVisibility', 'off'); hold on;
                        end
                        if ismember('XGB', top_names)
                            plot(1:length(x_labels), repmat(data(3,:), 1, 10), '-', 'LineWidth', 2.5, 'Color', XGB_color, 'HandleVisibility', 'off'); hold on;
                        end
                        if ismember('NN', top_names)
                            plot(1:length(x_labels), repmat(data(4,:), 1, 10), '-', 'LineWidth', 2.5, 'Color', NN_color, 'HandleVisibility', 'off'); hold on;
                        end
                    end
                end

                if strcmp(index, 'GY') && trnwin == 60
                    plot(nan, nan, '-',  'Color', nystrom_color_modified, 'LineWidth', 2.5, 'DisplayName', 'LTS-Nystrom');
                    plot(nan, nan, '-', 'Color', nystrom_random_color, 'LineWidth', 2.5, 'DisplayName', 'UTS-Nystrom');
                    plot(nan, nan, '--', 'Color', nystrom_random_color, 'LineWidth', 2.5, 'DisplayName', 'Ensemble-UTS-Nystrom');
                    plot(nan, nan, '-',  'Color', rff_color, 'LineWidth', 2.5, 'DisplayName', 'RFF');
                    plot(nan, nan, '--', 'Color', rff_color, 'LineWidth', 2.5, 'DisplayName', 'Ensemble-RFF');
                    plot(nan, nan, '-',  'Color', noise_color, 'LineWidth', 2.5, 'DisplayName', 'Noise');
                    plot(nan, nan, '--', 'Color', noise_color, 'LineWidth', 2.5, 'DisplayName', 'Ensemble-Noise');
                    plot(nan, nan, '-',  'Color', RF_color, 'LineWidth', 2.5, 'DisplayName', 'RF');
                    plot(nan, nan, '-',  'Color', CATB_color, 'LineWidth', 2.5, 'DisplayName', 'CATB');
                    plot(nan, nan, '-',  'Color', XGB_color, 'LineWidth', 2.5, 'DisplayName', 'XGB');
                    plot(nan, nan, '-',  'Color', NN_color, 'LineWidth', 2.5, 'DisplayName', 'NN');

                    if strcmp(metric, 'MSE')
                        lh = legend('show', 'Location', 'northeast');
                        set(lh, 'FontSize', 11);
                        lh.Units = 'normalized';
                        pos = lh.Position;
                        pos(1) = pos(1)+0.01;
                        pos(2) = pos(2)+0.01;
                        lh.Position = pos;
                    else
                        lh = legend('show', 'Location', 'southwest');
                        pos = lh.Position;
                        pos(1) = pos(1) ;
                        pos(2) = pos(2) - 0.08;
                        pos(3) = pos(3);
                        pos(4) = pos(4);
                        lh.Position = pos;
                        set(lh, 'FontSize', 11);
                    end
                else
                    legend('off');
                end

                xlabel('$\lambda$', 'Interpreter', 'latex');
                if strcmp(country, 'uk')
                    title(sprintf('UK-%s', metric_label), ...
                          'Interpreter', 'tex', ...
                          'FontName', 'Times New Roman', 'FontSize', 16);
                elseif strcmp(country, 'us')
                    title(sprintf('US-%s', metric_label), ...
                        'Interpreter', 'tex', ...
                          'FontName', 'TimesNewRoman', 'FontSize', 16);
                elseif strcmp(country, 'jpn')
                    title(sprintf('Japan-%s', metric_label), ...
                        'Interpreter', 'tex', ...
                          'FontName', 'TimesNewRoman', 'FontSize', 16);
                elseif strcmp(country, 'fra')
                    title(sprintf('France-%s', metric_label), ...
                        'Interpreter', 'tex', ...
                          'FontName', 'TimesNewRoman', 'FontSize', 16);
                else
                    title(sprintf('Canada-%s', metric_label), ...
                        'Interpreter', 'tex', ...
                          'FontName', 'TimesNewRoman', 'FontSize', 16);
                end
                set(gca, 'XTick', 1:length(x_labels));
                set(gca, 'XTickLabel', x_labels);
                y_limits = ylim;
                yticks(linspace(y_limits(1), y_limits(2), 5));
                grid off;

                add_market_to_combined(source_figure, combined_figures(i), d);
            end
        end
        for i = 1:length(metrics)
            out_file = fullfile(save_path, output_files{i, window_number});
            drawnow;
            exportgraphics(combined_figures(i), out_file, ...
                'ContentType', 'vector', 'BackgroundColor', 'white');
            close(combined_figures(i));
        end
    end
end

function data_struct = load_market_results(application_dir, index, trnwin, stride, maxP_rff)
    % Keep the original field order, which also fixes plotting and tie order.
    data_struct = struct();
    filename = sprintf('M1-LTS-RBF-nystrom-maxP-%d-trnwin-%d-gamma-7-stdize-1-demean-0-stride-%d.mat', ...
        trnwin, trnwin, stride);
    data_struct.M1_global = load_result(fullfile(application_dir, 'LTS-nystrom', ...
        'step2', 'combined_data_M1_7', index, filename));
    for M = [1,2]
        filename = sprintf('M%d-UTS-RBF-nystrom-maxP-%d-trnwin-%d-gamma-7-stdize-1-demean-0-stride-%d.mat', ...
            M, trnwin, trnwin, stride);
        data_struct.(sprintf('M%d_random', M)) = load_result(fullfile(application_dir, ...
            'UTS-nystrom', 'step2', sprintf('combined_data_M%d_7', M), index, filename));
    end
    for M = [1,2]
        filename = sprintf('M%d-nystrom-maxP-%d-trnwin-%d-gamma-2-stdize-1-demean-0.mat', ...
            M, maxP_rff, trnwin);
        data_struct.(sprintf('M%d_Noise', M)) = load_result(fullfile(application_dir, ...
            'noise', 'step2', sprintf('combined_data_M%d', M), index, filename));
    end
    for M = [1,2]
        filename = sprintf('M%d-rff-trnwin-%d-maxP-%d-gamma-2-stdize-1-demean-0-1930-2020.mat', ...
            M, trnwin, maxP_rff);
        data_struct.(sprintf('M%d_RFF', M)) = load_result(fullfile(application_dir, ...
            'rff', 'step2', sprintf('combined_data_M%d_2', M), index, filename));
    end
    data_struct.more = collect_ml_metrics(application_dir, index, trnwin);
end

function data = load_result(file_path)
    if ~isfile(file_path)
        error('plot_empirical:MissingResult', ...
            'Missing ApplicationCode step2 result: %s', file_path);
    end
    data = load(file_path);
end

function result = collect_ml_metrics(application_dir, index, trnwin)
    % Preserve collect_more: maximize SR_sqrt, then use that same candidate
    % for every metric, including MSE. No intermediate collection file is needed.
    models = {'RandomForest', 'CatBoost', 'XGBoost', 'NeuralNetwork'};
    metric_names = {'SR_sqrt', 'R2', 'ER', 'MSE'};
    result = struct();
    for m = 1:length(metric_names)
        result.(metric_names{m}) = nan(length(models), 1);
    end
    for j = 1:length(models)
        file_path = fullfile(application_dir, 'machine learning', models{j}, ...
            'step2', 'combined_data_M2', index, ...
            sprintf('M2-trnwin-%d-stdize-1-demean-0.mat', trnwin));
        data = load_result(file_path);
        if ~isfield(data, 'SR_sqrt')
            error('plot_empirical:MissingSR', 'SR_sqrt is missing: %s', file_path);
        end
        sr_values = data.SR_sqrt;
        valid_idx = find(~isnan(sr_values(:)));
        if isempty(valid_idx)
            error('plot_empirical:EmptySR', 'SR_sqrt has no available values: %s', file_path);
        end
        [~, relative_idx] = max(sr_values(valid_idx));
        best_idx = valid_idx(relative_idx);
        for m = 1:length(metric_names)
            metric = metric_names{m};
            if isfield(data, metric)
                value = data.(metric);
                if numel(value) ~= numel(sr_values)
                    error('plot_empirical:GridSize', ...
                        '%s and SR_sqrt have different grid sizes: %s', metric, file_path);
                end
                result.(metric)(j) = value(best_idx);
            else
                warning('plot_empirical:MissingMetric', '%s is missing: %s', metric, file_path);
            end
        end
    end
end

function add_market_to_combined(source_figure, combined_figure, market_number)
    % Preserve each original 700-by-500 plot, including its manual legend placement.
    drawnow;
    source_axes = get(source_figure, 'CurrentAxes');
    set(source_axes, 'Units', 'normalized');
    axes_position = get(source_axes, 'Position');
    source_legend = findobj(source_figure, 'Type', 'legend');
    legend_positions = zeros(numel(source_legend), 4);
    for k = 1:numel(source_legend)
        set(source_legend(k), 'Units', 'normalized');
        legend_positions(k, :) = get(source_legend(k), 'Position');
    end

    % Copy axes and legends together so the legend remains linked to its lines.
    copied_objects = copyobj([source_axes; source_legend(:)], combined_figure);
    tile_origins = [0, 0.5; 0.5, 0.5; 0, 0; 0.5, 0];
    tile_offset = [tile_origins(market_number, :), 0, 0];
    set(copied_objects(1), 'Units', 'normalized', ...
        'Position', axes_position / 2 + tile_offset);
    % copyobj can reset the title font size; restore the original value.
    copied_objects(1).Title.FontSize = source_axes.Title.FontSize;
    drawnow;
    for k = 1:numel(source_legend)
        set(copied_objects(k + 1), 'Units', 'normalized', ...
            'Position', legend_positions(k, :) / 2 + tile_offset);
    end
    close(source_figure);
end
