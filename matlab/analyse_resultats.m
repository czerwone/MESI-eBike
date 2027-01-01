clear; close all; clc;

% Read the CSV as a table, using the first row as variable names
opts = detectImportOptions('eBike.csv','NumHeaderLines',0);
T = readtable('eBike.csv',opts);

% If 'data' variable is expected to be a table named data, assign it
data = T;
% Optionally display first few rows
head(data)
% Remove rows where the 'id' column is less than 170
if any(strcmpi('id', data.Properties.VariableNames))
    % Ensure numeric type for comparison
    idVals = data.id;
    if ~isnumeric(idVals)
        idVals = str2double(string(idVals));
    end
    data(idVals < 170, :) = [];
else
    error('The table does not contain a variable named ''id''.');
end

data.assist_level(data.assist_level > 4) = 0;


% Sort rows by 'id' in ascending order
if any(strcmpi('id', data.Properties.VariableNames))
    % Ensure numeric ids for proper sorting
    idVals = data.id;
    if ~isnumeric(idVals)
        idVals = str2double(string(idVals));
    end
    [~, sortIdx] = sort(idVals, 'ascend', 'MissingPlacement', 'last');
    data = data(sortIdx, :);
else
    error('The table does not contain a variable named ''id''.');
end
% Check for 'altitude' variable and plot it
if any(strcmpi('altitude', data.Properties.VariableNames))
    alt = data.altitude;
    % Convert to numeric if necessary
    if ~isnumeric(alt)
        alt = str2double(string(alt));
    end
    % Create simple plot
    figure;
    subplot(3, 1, 1);
    plot(alt, '-b', 'LineWidth', 1.5);
    ylabel('Altitude [m]');
    grid on;
else
    error('The table does not contain a variable named ''altitude''.');
end
% Plot 'pedal_torque' column
if any(strcmpi('pedal_torque', data.Properties.VariableNames))
    torque = data.pedal_torque;
    if ~isnumeric(torque)
        torque = str2double(string(torque));
    end
    subplot(3, 1, 2);
    plot(torque, '-r', 'LineWidth', 1.5);
    ylabel('Couple [1/10 N.m]');
    grid on;
else
    error('The table does not contain a variable named ''pedal_torque''.');
end

% Plot 'instant_power' column
if any(strcmpi('instant_power', data.Properties.VariableNames))
    pwr = data.instant_power;
    if ~isnumeric(pwr)
        pwr = str2double(string(pwr));
    end
    % Prepare optional assist level if present
    hasAssist = any(strcmpi('assist_level', data.Properties.VariableNames));
    if hasAssist
        assist = data.assist_level;
        if ~isnumeric(assist)
            assist = str2double(string(assist));
        end
        % Ensure same length by trimming/padding if necessary
        n = max(numel(pwr), numel(assist));
        pwr = reshape(pwr, [], 1);
        assist = reshape(assist, [], 1);
        if numel(pwr) < n, pwr(end+1:n) = NaN; end
        if numel(assist) < n, assist(end+1:n) = NaN; end
    end
    subplot(3, 1, 3);
    plot(pwr, '-', 'LineWidth', 1.5);
    hold on;
    if hasAssist
        yyaxis right
        plot(assist, '-m', 'LineWidth', 1.2);
        ylabel('Niveau d''assistance');
        yyaxis left
    end
    hold off;
    ylabel('Puissance instantannée (moteur) [1/100 W]');
    grid on;
else
    error('The table does not contain a variable named ''instant_power''.');
end