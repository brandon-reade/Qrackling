function [turbulence_loss, turbulent_beam_width, r0, diagnostics] = turbulenceLoss( ...
        kind, receiver, transmitter, direction, options)
% turbulenceLoss
%
% Computes the turbulence-induced loss for a free-space optical link.
% Applies beam spreading models based on elevation, wavelength, and
% atmospheric turbulence profiles.
%
% Syntax:
% [turbulence_loss, turbulent_beam_width, r0] = ...
%     turbulenceLoss(kind, receiver, transmitter, direction, options)
%
% Inputs:
% kind        - (1,1) string, either "beacon" or "qkd"
% receiver    - (1,1) nodes.Located_Object, receiving node
% transmitter - (1,1) nodes.Located_Object, transmitting node
% direction   - (1,1) nodes.LinkDirection, link direction
% options     - struct with optional field:
%   .SpotSize - (1,N) double, geometric spot size (optional)
%
% Outputs:
% turbulence_loss      - (1,N) units.Loss, loss due to turbulence
% turbulent_beam_width - (1,N) double, beam width after turbulence
% r0                   - (1,N) double, Fried parameter
% diagnostics          - used to inspect various turbulence parameters

    arguments
        kind {mustBeMember(kind, ["beacon", "qkd"])}
        receiver (1,1) {utilities.mustBeSubclassOf(receiver, 'nodes.LocatedObject')}
        transmitter (1,1) {utilities.mustBeSubclassOf(transmitter, 'nodes.LocatedObject')}
        direction (1,1) nodes.LinkDirection
        options.SpotSize = []
    end

    %% Determine wavelength
    switch kind
        case "beacon"
            if isempty(transmitter.beacon)
                error('Transmitter.beacon must not be empty')
            end
            if isempty(receiver.camera)
                error('Receiver.camera must not be empty')
            end
            wavelength = transmitter.beacon.wavelength;

        case "qkd"
            wavelength = transmitter.source.wavelength;
    end

    %% Compute link geometry
    [~, elevation, link_length] = relativeHeadingAndElevation(transmitter, receiver);

    % put elevation and link length into 1-by-N row vectors
    elevation = elevation(:).';
    link_length = link_length(:).';

    %% Determine altitude bounds and turbulence model
    switch direction
        case nodes.LinkDirection.Downlink
            bottom_height = receiver.altitude;
            top_height = transmitter.altitude;
            turbulence_model = receiver.environment.turbulence_model;

        case nodes.LinkDirection.Uplink
            bottom_height = transmitter.altitude;
            top_height = receiver.altitude;
            turbulence_model = transmitter.environment.turbulence_model;

            % Elevation must be positive for turbulence calculations
            elevation = elevation + 180;
        otherwise
            error('Turbulence loss is only implemented for uplinks and downlinks.');
    end

    %% Identify valid time steps and setup diagnostics
    visible = elevation > 0;                                                % satellite is visible only when above the horizon
    n = numel(elevation);

    diagnostics = struct( ...
        'visible', visible, ...
        'r0', nan(1, n), ...
        'beta0', nan(1, n), ...
        'scintillation_index', nan(1, n), ...
        'log_amplitude_variance', nan(1, n), ...
        'scintillation_efficiency', nan(1, n), ...
        'geometric_beam_width', nan(1, n), ...
        'turbulent_beam_width', nan(1, n), ...
        'beam_spreading_efficiency', nan(1, n), ...
        'slew_rate', nan(1, n), ...
        'greenwood_frequency', nan(1, n), ...
        'temporal_phase_variance', nan(1, n), ...
        'temporal_efficiency', nan(1 ,n), ...
        'spatial_phase_variance', nan(1, n), ...
        'spatial_efficiency', nan(1, n));

    % The loss calculation uses zero transmission outside LOS.
    full_efficiency = zeros(1, n);
    turbulent_beam_width = [];
    r0 = [];

    if ~any(visible)
        turbulence_loss = units.Loss(full_efficiency);
        return
    end

    % Heights can be scalar or one value per simulation sample.
    bottom_visible = localVisibleHeights(bottom_height, visible, 'BottomHeight');
    top_visible = localVisibleHeights(top_height, visible, 'TopHeight');

    %% Determine geometric spot size
    geometric_spot_size = options.SpotSize;                                 % geometric spot size is 1/e^2 beam diameter fro QKD channels

    geometric_spot_size = options.SpotSize;
    if isempty(geometric_spot_size)
        [~, geometric_spot_size] = nodes.geometricLoss( ...
            kind, receiver, transmitter, 'LinkLength', link_length);
    end

    geometric_spot_size = geometric_spot_size(:).';

    if numel(geometric_spot_size) == n
        geometric_spot_size = geometric_spot_size(visible);
    elseif numel(geometric_spot_size) ~= nnz(visible)
        error('TurbulenceLoss:SpotSizeDimensionMismatch', ...
            'SpotSize must contain %d full-timeline or %d visible samples.', ...
            n, nnz(visible));
    end


    %% Compute beam spreading due to turbulence
    [turbulent_beam_width, r0] = beamSpread( ...
        turbulence_model, ...
        direction, ...
        wavelength, ...
        elevation(visible), ...
        link_length(visible), ...
        geometric_spot_size, ...
        'BottomHeight', bottom_visible, ...
        'TopHeight', top_visible);

    % Beam efficiency is approximate geometric power-capture fraction. 
    beam_efficiency = ...                                                   %Not sure if this is a valid SMF coupling-efficiency model, derive from spatial mode overlap.
        (geometric_spot_size(:).' ./ turbulent_beam_width(:).').^2;

    % set the diagnostics values
    diagnostics.r0(visible) = r0;
    diagnostics.geometric_beam_width(visible) = geometric_spot_size;
    diagnostics.turbulent_beam_width(visible) = turbulent_beam_width;
    diagnostics.beam_spreading_efficiency(visible) = beam_efficiency;

    
    %% Compute SMF scintillation efficiency
    scintillation_efficiency = ones(size(beam_efficiency));
    if kind == "qkd" && receiver.qkd_smf_coupled
        [scintillation_efficiency, log_var, scint_index, beta0] = ...
            compute_scintillation( ...
                turbulence_model, ...
                wavelength, ...
                elevation(visible), ...
                receiver.telescope.diameter, ...
                link_length(visible), ...
                'BottomHeight', bottom_visible, ...
                'TopHeight', top_visible);

        diagnostics.beta0(visible) = beta0;
        diagnostics.scintillation_index(visible) = scint_index;
        diagnostics.log_amplitude_variance(visible) = log_var;
        diagnostics.scintillation_efficiency(visible) = scintillation_efficiency;
    end

    %% Compute the AO system efficiency
    ao_efficiency = ones(size(beam_efficiency));

    if kind=="qkd" && receiver.qkd_smf_coupled
            ao = receiver.adaptive_optics;
            if ao.enabled
                if direction ~= nodes.LinkDirection.Downlink
                    error('TurbulenceLoss:UnsupportedAODirection', ...
                        'AO slew coupling is currently implemented for downlinks only.');
                end

                % Differentiate the full pass, then select visible samples.
                satellite = transmitter;
                ground_station = receiver;
                t_s = seconds(satellite.time(:) - satellite.time(1));
                los = satellite.computeDirection(ground_station);
        
                if numel(t_s) < 2
                    error('TurbulenceLoss:InsufficientSlewSamples', ...
                        'At least two time samples are required to calculate AO slew.');
                end
        
                % Calculate slew rate
                slew = nodes.slewRate(t_s, los);

                if numel(slew) ~= n
                    error('TurbulenceLoss:SlewDimensionMismatch', ...
                        'Slew samples must match the link timeline.');
                end
            
                slew_visible = slew(visible);
                diagnostics.slew_rate(visible) = slew_visible;
        
                % Calculate Greenwood frequency
                fG = compute_greenwood_frequency( ...
                    turbulence_model, wavelength, elevation(visible), ...
                    slew_visible, ao, ...
                    'BottomHeight', bottom_visible, ...
                    'TopHeight', top_visible);
        
                % Calculate temporal efficiency
                [temporal_efficiency, temporal_variance] = ...
                    compute_AO_temporal_efficiency( ...
                        turbulence_model, fG, ao.f_3dB);
        
                % Calculate spatial efficiency
                [spatial_efficiency, ~, ~, spatial_variance] = ...
                    compute_AO_spatial_efficiency( ...
                        turbulence_model, ao.max_zernike_correction, ...
                        r0, receiver.telescope.diameter);
        
                diagnostics.greenwood_frequency(visible) = fG;
                diagnostics.temporal_phase_variance(visible) = temporal_variance;
                diagnostics.temporal_efficiency(visible) = temporal_efficiency;
                diagnostics.spatial_phase_variance(visible) = spatial_variance;
                diagnostics.spatial_efficiency(visible) = spatial_efficiency;
        
                ao_efficiency = spatial_efficiency(:).' .* temporal_efficiency(:).';
            end

    end

    % When SMF used but AO is disabled use the non-corrected model.
    % Temporal is ignored, tip-tilt correction can be ignored or applied
    if kind=="qkd" && receiver.qkd_smf_coupled && ~receiver.adaptive_optics.enabled
        if ~receiver.adaptive_optics.tip_tilt_enabled
            ao.max_zernike_correction = 0;
            [ao_efficiency, ~, ~, spatial_variance] = ...
                compute_AO_spatial_efficiency( ...
                    turbulence_model, ao.max_zernike_correction, ...
                    r0, receiver.telescope.diameter);
        else  
            ao.max_zernike_correction=2;
            [ao_efficiency, ~, ~, spatial_variance] = ...
                compute_AO_spatial_efficiency( ...
                    turbulence_model, ao.max_zernike_correction, ...
                    r0, receiver.telescope.diameter);
        end
        diagnostics.spatial_phase_variance(visible) = spatial_variance;
        diagnostics.spatial_efficiency(visible) = spatial_efficiency;
    end
    
    full_efficiency(visible) = beam_efficiency .* scintillation_efficiency(:).' .* ao_efficiency;
    turbulence_loss = units.Loss(full_efficiency);

end

function selected = localVisibleHeights(heights, visible, name)
    if isscalar(heights)
        selected = heights;
        return
    end

    if numel(heights) ~= numel(visible)
        error('TurbulenceLoss:HeightDimensionMismatch', ...
            '%s must be scalar or contain %d samples.', ...
            name, numel(visible));
    end

    heights = heights(:).';
    selected = heights(visible);
end