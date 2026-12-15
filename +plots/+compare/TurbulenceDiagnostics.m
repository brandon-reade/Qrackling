function fig = TurbulenceDiagnostics(Results, options)
% Plot diagnostics already stored in PassSimulationResult objects.
%
% MaskMode:
%   "los"       - elevation > 0
%   "elevation" - result.elevation_mask
%   "active"    - sifted key rate > 0, as in LossComparison

    arguments
        Results cell
        options.Wavelengths double = []
        options.MaskMode (1,1) string ...
            {mustBeMember(options.MaskMode, ["los", "elevation", "active"])} = "los"
    end

    n = numel(Results);
    if n == 0
        error('Results must not be empty.');
    end

    if ~isempty(options.Wavelengths) && numel(options.Wavelengths) ~= n
        error('Wavelengths must contain one value per result.');
    end

    fig = figure('Name', 'Turbulence diagnostics', 'NumberTitle', 'off');
    tl = tiledlayout(fig, 3, 2, 'TileSpacing', 'compact');

    labels = {
        'Fried parameter r_0 (m)'
        'Spherical-wave Rytov variance \beta_0'
        'Scintillation index'
        'Log-amplitude variance'
        'Scintillation efficiency'
        'Scintillation loss (dB)'
    };

    ax = gobjects(1, 6);
    for j = 1:6
        ax(j) = nexttile(tl);
        hold(ax(j), 'on');
        grid(ax(j), 'on');
        xlabel(ax(j), 'Time');
        ylabel(ax(j), labels{j});
    end

    for i = 1:n
        res = Results{i};
        d = res.turbulence_diagnostics;
        t = res.time(:);

        required = {'r0', 'beta0', 'scintillation_index', ...
            'log_amplitude_variance', 'scintillation_efficiency'};

        if ~all(isfield(d, required))
            error('Result %d does not contain turbulence diagnostics.', i);
        end

        switch options.MaskMode
            case "los"
                mask = res.elevation(:) > 0;
            case "elevation"
                mask = res.elevation_mask(:);
            case "active"
                mask = res.sifted_key_rate(:) > 0;
        end

        if numel(mask) ~= numel(t)
            error('Mask length does not match time for result %d.', i);
        end

        efficiency = d.scintillation_efficiency(:);
        values = { ...
            d.r0(:), ...
            d.beta0(:), ...
            d.scintillation_index(:), ...
            d.log_amplitude_variance(:), ...
            efficiency, ...
            -10 * log10(efficiency)};

        if isempty(options.Wavelengths)
            label = sprintf('System %d', i);
        else
            label = sprintf('%g nm', options.Wavelengths(i));
        end

        for j = 1:6
            y = values{j};

            if numel(y) ~= numel(t)
                error('Diagnostic %d has the wrong length for result %d.', j, i);
            end

            % NaNs preserve gaps rather than joining separate visible periods.
            y(~mask) = NaN;

            if j == 2
                % Log scale reveals the pass centre despite the horizon spike.
                y(y <= 0) = NaN;
                semilogy(ax(j), t, y, 'DisplayName', label);
            else
                plot(ax(j), t, y, 'DisplayName', label);
            end
        end
    end

    legend(ax(1), 'Location', 'best');
end