classdef TurbulenceModel
    % TurbulenceModel
    %
    % Contains arguments describing atmospheric turbulence according to the
    % Hufnagel-Valley model.
    %
    % Reference for Cn^2 turbulence and uplink beam spread (uplink):
    % Adaptive optics benefit for quantum key distribution uplink from ground to a satellite 
    % doi: 10.1515/aot-2020-0017
    %
    % Updated Cn^2 equation including OGS height: 
    % Atmospheric modeling of free-space optical transmission: satellite downlinks and horizontal channels
    % doi: 10.1007/s11082-025-08505-5
    %
    % Scintillation and AO correction efficiency: 
    % Intermodal quantum key distribution over an 18-km free-space channel
    % doi: 10.1038/s41534-026-01358-0
    %
    % Greenwood Frequency:
    % Link budget assessment for GEO feeder links based on optical technology
    % doi: https://doi.org/10.1002/sat.1371
    % 
    % - If we measure Zernike coefficient variances (as in ref. above), we can estimate r0 that way which is verified to be accurate.
    % - We could also use numerical simulations for the Zernike coefficients and find r0 that way.
    %
    % This model is essential for fibre coupling and AO efficiency calculations 
    %
    % Syntax:
    % hv = environment.TurbulenceModel('Preset', 'HV5-7')
    % hv = environment.TurbulenceModel('Preset', 'none', ...
    %     'magnitudes', M, 'heights', H)

    
    %% Properties
    properties
        % magnitudes
        %
        % Vector of exponential magnitudes for the HV model terms.
        magnitudes (1, :) {mustBeNonnegative} = ...
            [17e-15, 27e-17, 3.59e-53]

        % heights
        %
        % Vector of exponential height decay lengths (m).
        heights (1, :) {mustBeNonnegative} = ...
            [100, 1500, 1000]

        % r0
        %
        % the fried parameter (length scale of turbulence at the receiver)
        % in m. By default, this is calculated, but can be set instead
        r0 (1,:) {mustBeNonnegative} = []                                   % for uplink and downlink, this is always referenced to the OGS plane (in meteres)

        powers (1,:) {mustBeInteger, mustBeNonnegative} = [0, 0, 10]        % used for the coefficients in HV model (C has h^10 term)

        high_altitude_wind_rms {mustBeNonnegative, mustBeScalarOrEmpty} = []
    end


    %% Public methods
    methods
        function hv = TurbulenceModel(options)
            % TurbulenceModel
            %
            % Construct a TurbulenceModel object, using either a preset or
            % user-specified magnitudes and heights.
            %
            % Name-Value options:
            % magnitudes - (1xN) numeric, nonnegative
            % heights    - (1xN) numeric, nonnegative
            % Preset     - one of:
            %              {'HV5-7','2HV5-7','HV10-10','HV15-12','none'}
            %              default 'none'
            % r0         - (1,1) numeric, nonnegative

            arguments
                options.magnitudes (1, :) {mustBeNonnegative} = []
                options.heights (1, :) {mustBeNonnegative} = []
                options.Preset {mustBeMember(options.Preset, ...
                    {'HV5-7','2HV5-7','HV10-10','HV15-12','none'})} = 'none'
                options.r0 {mustBeNonnegative,mustBeScalarOrEmpty} = []
                options.HighAltitudeWindRMS {mustBeNonnegative, mustBeScalarOrEmpty} = []
            end

            hv.high_altitude_wind_rms = options.HighAltitudeWindRMS;
            hv.powers = [0, 0, 10];

            % No preset: must provide magnitudes and heights, or r0
            if isequal(options.Preset, 'none')
                if isempty(options.r0)
                    assert(~(isempty(options.magnitudes) || isempty(options.heights)), ...
                        'If no preset and no r0 are provided, must provide magnitudes and heights')
                    assert(length(options.magnitudes) == length(options.heights), ...
                        'Magnitudes and heights must be the same length')
    
                    hv.magnitudes = options.magnitudes;
                    hv.heights = options.heights;
                else
                    assert(isscalar(options.r0)&&options.r0>=0, ...
                        'If r0 is provided, must be scalar and non-negative')
                    hv.r0 = options.r0;
                end

            end

            % Otherwise, apply preset
            switch options.Preset
            
                case 'HV5-7'
                    hv.magnitudes = [17e-15, 27e-17, 3.59e-53];
                    hv.heights = [100, 1500, 1000];
                    hv.powers = [0, 0, 10];
            
                case '2HV5-7'
                    hv.magnitudes = [34e-15, 54e-17, 7.18e-53];
                    hv.heights = [100, 1500, 1000];
                    hv.powers = [0, 0, 10];
            
                case 'HV10-10'
                    hv.magnitudes = [4.5e-15, 9e-17, 2e-53];
                    hv.powers = [0, 0, 10];
            
                case 'HV15-12'
                    hv.magnitudes = [2e-15, 7e-17, 1.54e-53];
                    hv.powers = [0, 0, 10];
            
                case 'none'
                    % Already handled above
            
            end
        end


        %% Calculate refractive index coefficient
        function cn2_val = cn2(TurbulenceModel, h, options)
            % Compute the HV model Cn^2 value at altitude h.
            % Reference can be either with respect to sea level or altitude
            % h, or the OGS specific reference plane can be used


            arguments
                TurbulenceModel environment.TurbulenceModel
                h {mustBeNonnegative}
                options.GroundStationAltitude {mustBeNonnegative} = []
                options.WindSpeedRMS {mustBeNonnegative} = []
            end
        
            cn2_val = zeros(size(h));
        
            if isempty(options.GroundStationAltitude)

                % Conventional HV model (10.1515/aot-2020-0017)
                for i = 1:numel(TurbulenceModel.magnitudes)
                    cn2_val = cn2_val + ...
                        TurbulenceModel.magnitudes(i) .* ...
                        h.^TurbulenceModel.powers(i) .* ...
                        exp(-h ./ TurbulenceModel.heights(i));
                end
            else
                % OGS HV model (https://doi.org/10.1007/s11082-025-08505-5)
                % CHECK HOW "h" IS PASSED IN THIS!!!!
                h_OGS = options.GroundStationAltitude;


                C0 = TurbulenceModel.magnitudes(1);                         % Ground-layer magnitude, reference value of Cn2 at sea level (https://doi.org/10.1007/s11082-025-08505-5)
                B0 = TurbulenceModel.magnitudes(2);                         % Troposphere magnitude

                % assign the wind speed
                if ~isempty(options.WindSpeedRMS)
                    vrms = options.WindSpeedRMS;
                else
                    vrms = TurbulenceModel.high_altitude_wind_rms;
                end

                % Tropopause magnitude
                if isempty(vrms)
                    % set the magnitude directly if no wind speed given
                    C = TurbulenceModel.magnitudes(3);
                else
                    % calculate C based on wind speed rms
                    C = 8.148e-56 * vrms^2;                                     % This is used in https://doi.org/10.1007/s11082-025-08505-5 for their HV model
                                                                                % This is the general coefficient for the high-altitude wind parameter HV term, NOT wind speed measured at OGS   
                end
                hA = TurbulenceModel.heights(1);
                hB = TurbulenceModel.heights(2);
                hC = TurbulenceModel.heights(3);

                % Ground-layer (OGS altitude adjusted)
                ground_term = C0 .* exp(-h_OGS ./ 700) .* exp((h_OGS - h) ./ hA);
            
                % Tropospheric contribution
                troposhere_term = B0 .* exp(-h ./ hB);
            
                % Tropopause contribution
                tropopause_term = C .* h.^10 .* exp(-h ./ hC);
            
                cn2_val = ground_term + troposhere_term + tropopause_term;
            end

        
        end


        %% Calculate Fried Parameter
        function r0_val = compute_r0(TurbulenceModel, ...
                link_direction, ...
                wavelength, ...
                elevation, ...
                options)
            % r0
            %
            % Compute the Fried parameter (r0) for given link conditions.
            %
            % Syntax:
            % r0_val = compute_r0(TurbulenceModel, link_direction, wavelength, ...
            %     elevation, 'BottomHeight', b, 'TopHeight', t)
            %
            % Inputs:
            % link_direction - nodes.LinkDirection
            % wavelength     - numeric (nm)
            % elevation      - numeric degrees from horizon
            % BottomHeight   - start height (m), scalar or array
            % TopHeight      - end height (m), scalar or array
            %
            % Outputs:
            % r0_val - same size as elevation

            arguments
                TurbulenceModel (1, 1) environment.TurbulenceModel
                link_direction (1, 1) nodes.LinkDirection
                wavelength (1, 1) {mustBeNonnegative}
                elevation {mustBeNonnegative}
                options.BottomHeight {mustBeNumeric} = 0
                options.TopHeight {mustBeNumeric} = 500E3
                options.AtmosphereTopHeight {mustBeNumeric} = 30e3          % captures 99.9% of turbulence impact up to 30km
            end

            % Expand scalar height parameters
            if isscalar(options.BottomHeight)
                options.BottomHeight = ...
                    ones(size(elevation))*options.BottomHeight;
            end
            if isscalar(options.TopHeight)
                options.TopHeight = ...
                    ones(size(elevation))*options.TopHeight;
            end
            if isscalar(options.AtmosphereTopHeight)
                options.AtmosphereTopHeight = ...
                    ones(size(elevation))*options.AtmosphereTopHeight;
            end

            % Perform integration for each elevation element
            definite_integral = zeros(size(elevation));
            for i = 1:numel(definite_integral)
                bottom = options.BottomHeight(i);
                top = options.TopHeight(i);
                integration_top = min(top, options.AtmosphereTopHeight(i));    % set the limit for the integral
                
                if top <= bottom
                    error('TopHeight must be greater than BottomHeight');
                end

                if integration_top <= bottom
                    definite_integral(i) = 0;
                    continue
                end

                % Define integrand based on link direction
                switch link_direction
                    case nodes.LinkDirection.Uplink
                        weight = @(h) ((1 - (h - bottom) ./ (top - bottom)) .^ (5/3));    % THIS IS EFFECTIVE UPLINK PARAMETER AS PER Pugh et al. ref.
    
                    case nodes.LinkDirection.Downlink
                        weight = @(h)((1 - (h - bottom) ./ (top - bottom)) .^ (5/3));     %  reference always accounts for turbulence with respect to OGS as the bottom plane so use the same geometry as uplink 
                                                                                          %  THIS IS FOR RECEIVER PLANE r0 AT OGS
    
                    case nodes.LinkDirection.Intersatellite
                        weight = @(h, top, bottom) zeros(size(h));
    
                    case nodes.LinkDirection.Terrestrial
                        error('Terrestrial links not implemented yet')
                end

                % Complete integrand
                integrand = @(h) cn2(TurbulenceModel, h, 'GroundStationAltitude', bottom) .* weight(h);

                % Integrate
                definite_integral(i) = integral( ...
                    integrand, bottom, integration_top, ...
                    'RelTol', 1e-8, ...
                    'AbsTol', 1e-20);                                       % tolerance much smaller than MATLAB default

                %{ 
                THIS IS FOR SEGMENTED ATMOSPHERE INTEGRATION

                hA = TurbulenceModel.heights(1);
                hB = TurbulenceModel.heights(2);
                hC = TurbulenceModel.heights(3);
                
                breaks = [ ...
                    bottom, ...
                    bottom + 5*hA, ...
                    bottom + 10*hA, ...
                    5*hB, ...
                    10*hC, ...
                    20*hC, ...
                    integration_top];
                
                breaks = unique(sort(breaks( ...
                    breaks >= bottom & breaks <= integration_top)));
                
                for j = 1:numel(breaks)-1
                
                    definite_integral(i) = definite_integral(i) + ...
                        integral(integrand, breaks(j), breaks(j+1), ...
                            'RelTol', 1e-8, ...
                            'AbsTol', 1e-20);
                
                end
                %}
            
            end

            % Compute constants
            k = 2 * pi / (wavelength * 1E-9);  % Wave number
            zenith = 90 - elevation;           % Zenith angle (deg)
            sec_zenith = secd(zenith);         % Secant of zenith angle

            % Calculate r0
            r0_val = (0.423 * k^2 .* sec_zenith .* definite_integral) .^ (-3/5);
        end

        function model = set.r0(model,r0)
            % set.r0
            %
            % set r0 value of turbulence model (prevents calculation in
            % future)
            %
            % Syntax:
            % model.r0 = r0
            % 
            % Inputs:
            % model - scalar TurbulenceModel
            % r0 - fried parameter >=0, either scalar or vector with
            % dimensions equal to number of time steps
            %
            % Outputs:
            % model - scalar TurbulenceModel
            arguments
                model (1,1) environment.TurbulenceModel
                r0 (1,:) {mustBeNonnegative}
            end
            model.r0 = r0;
        end

        %% Calculate Downlink Greenwood Frequency (Hz)
        function fG = compute_greenwood_frequency(TurbulenceModel, wavelength, elevation, slew, ao, options)
            arguments
                TurbulenceModel (1,1) environment.TurbulenceModel
                wavelength (1,1) double {mustBeReal, mustBeFinite, mustBePositive}
                elevation double {mustBeReal, mustBeFinite}
                slew double {mustBeReal, mustBeFinite, mustBeNonnegative}   % slew: line-of-sight angular speed [rad/s]
                ao (1,1) components.AOSystem
                options.BottomHeight double {mustBeReal, mustBeFinite, mustBeNonnegative} = 0
                options.TopHeight double {mustBeReal, mustBeFinite, mustBePositive} = 500e3
                options.AtmosphereTopHeight (1,1) double ...
                    {mustBeReal, mustBeFinite, mustBePositive} = 30e3
            end

            % initialise parameters
            output_size = size(elevation);
            elevation = elevation(:).';
            slew = slew(:).';
            bottom = options.BottomHeight(:).';
            top = options.TopHeight(:).';
            n = numel(elevation);
            fG = zeros(1, n);


            if isscalar(slew), slew = repmat(slew, 1, n); end
            if isscalar(bottom), bottom = repmat(bottom, 1, n); end
            if isscalar(top), top = repmat(top, 1, n); end

            for i = 1:n
                h0 = bottom(i);
                h1 = min(top(i), options.AtmosphereTopHeight);
        
                if h1 <= h0
                    continue
                end
        
                sin_el = sind(elevation(i));
        
                % h is altitude above sea level. The slew term uses distance
                % from the ground station to the layer along the line of sight.
                wind = @(h) ao.ground_wind_speed ...
                    + ao.peak_wind_speed .* exp(-((h - 9400)./4800).^2) ...
                    + slew(i) .* (h - h0) ./ sin_el;                        % slew * distance to layer is an effective wind speed assumption, doi: 
        
                integrand = @(h) cn2(TurbulenceModel, h, ...
                    'GroundStationAltitude', h0) .* wind(h).^(5/3);
        
                vertical_integral = integral(integrand, h0, h1, ...
                    'RelTol', 1e-8, 'AbsTol', 1e-20);
        
                % Plane-parallel approximation: ds = dh / sin(elevation).
                fG(i) = 2.31 * (wavelength * 1E-9)^(-6/5) ...
                    * (vertical_integral / sin_el)^(3/5);
            end
        
            fG = reshape(fG, output_size);
        end



        %% Calculate Beam Spread
        function [expanded_beam, r0_val] = beamSpread(TurbulenceModel, ...
                link_direction, ...
                wavelength, ...
                elevation, ...
                length, ...
                geometric_beam_width, ...
                options)
            % beamSpread
            %
            % Compute turbulent beam spreading for a link.
            %
            % Syntax:
            % [expanded_beam, r0_val] = beamSpread(TurbulenceModel, ...
            %     link_direction, wavelength, elevation, length, ...
            %     geometric_beam_width, 'BottomHeight', b, 'TopHeight', t)
            %
            % Outputs:
            % expanded_beam - beam diameter at receiver (m)
            % r0_val        - Fried parameter (m)

            arguments
                TurbulenceModel (1, 1) environment.TurbulenceModel
                link_direction (1, 1) nodes.LinkDirection
                wavelength (1, 1) {mustBeNonnegative}

                % Must have consistent dimensions
                elevation {mustBeNonnegative}
                length {mustBeNonnegative}
                geometric_beam_width {mustBePositive}                       % geometric beam width is 1/e^2 beam diameter for QKD channel

                options.BottomHeight {mustBeNumeric} = 0
                options.TopHeight {mustBeNumeric} = 500E3
                options.AtmosphereTopHeight {mustBeNumeric} = 30e3          % captures 99.9% of turbulence impact up to 30km
            end

            % Verify dimension consistency
            assert(isequal(size(elevation), size(length)) && ...
                   isequal(size(length), size(geometric_beam_width)), ...
                   'elevation, length and geometric_beam_width must have the same dimensions');

            %% First, check if r0 is already set and compute if not
            if isempty(TurbulenceModel.r0)
                r0_val = compute_r0(TurbulenceModel, ...
                    link_direction, ...
                    wavelength, ...
                    elevation, ...
                    'BottomHeight', options.BottomHeight, ...
                    'TopHeight', options.TopHeight, ...
                    'AtmosphereTopHeight', options.AtmosphereTopHeight);
            elseif isscalar(TurbulenceModel.r0)
                r0_val = TurbulenceModel.r0 * ones(size(length));
            else
                r0_val = TurbulenceModel.r0;
                assert(isequal(size(r0_val),size(length)), ...
                    "if r0 is specified as a vector, it should be consistent with the time dimension of simulation" + ...
                    "here, time is (%s), and r0 is (%s)",num2str(size(length)),num2str(size(r0_val)))
            end


            %% Then, compute turbulent expansion distance
            k = 2 * pi / (wavelength * 1E-9);   % Wave number [1/m]
            switch link_direction
                case nodes.LinkDirection.Uplink
                    % Uplink long-term turbulence spreading
                    turbulent_beam_expansion = ...
                        sqrt(2) * 4.2 * length ./ (k * r0_val);
           
                case nodes.LinkDirection.Downlink
                    % Placeholder until a downlink specific model is
                    % implemented
                    %
                    % It is generally safe to neglect turbulence induced
                    % downlink beam expansion (https://doi.org/10.1007/s11082-025-08505-5)
            
                    turbulent_beam_expansion = zeros(size(length));
            end

            %% Finally, calculate expanded beam width
            geometric_beam_radius = geometric_beam_width / 2;
            expanded_beam = 2* sqrt( ...
                geometric_beam_radius.^2 + ...
                turbulent_beam_expansion.^2);
        end

        %% Calculate SMF Scintillation efficiency
        function [scint_efficiency, log_var, scint_index, beta0] = compute_scintillation(...
                TurbulenceModel, wavelength, elevation, receiver_diameter, ...
                link_length, options)
            % Computes aperture-averaged scintillation and its
            % contribution to SMF coupling efficiency.
            %
            % Reference:
            % Intermodal quantum key distribution over an 18-km free-space channel
            % doi: 10.1038/s41534-026-01358-0
            %
            % Log var is the log-amplitude variance for a spherical wave
            % scintillation index is aperture averaged
            % beta0 is spherical wave Kolgomorov turbulence Rytov variance
            %
            % The aperture averaging is taken from the paper's homogenous
            % horizontal channel as an approximation. Alternative approach, 
            % clarification against phase screen model (and r0 clarification 
            % against Shack-Hartmann sensor) should be investigated.

            arguments
                TurbulenceModel (1, 1) environment.TurbulenceModel
                wavelength (1, 1) {mustBeNonnegative}                       % nm
                elevation {mustBeNonnegative}
                receiver_diameter (1,1) double {mustBePositive}             % m
                link_length double {mustBePositive}                         % slant range (m)

                options.BottomHeight {mustBeNumeric} = 0
                options.TopHeight {mustBeNumeric} = 500E3
                options.AtmosphereTopHeight {mustBeNumeric} = 30e3          % captures 99.9% of turbulence impact up to 30km
            end


            % Expand scalar height parameters
            if isscalar(options.BottomHeight)
                options.BottomHeight = ...
                    ones(size(elevation))*options.BottomHeight;
            end
            if isscalar(options.TopHeight)
                options.TopHeight = ...
                    ones(size(elevation))*options.TopHeight;
            end
            if isscalar(options.AtmosphereTopHeight)
                options.AtmosphereTopHeight = ...
                    ones(size(elevation))*options.AtmosphereTopHeight;
            end

            k = 2 * pi / (wavelength * 1E-9);                               % Wave number [1/m]

            % Initialise outputs
            scint_efficiency = ones(size(elevation));
            log_var = zeros(size(elevation));
            scint_index = zeros(size(elevation));  
            beta0 = zeros(size(elevation));

            % Calculate scintillation for each time sample
            for i=1:numel(elevation)
                bottom = options.BottomHeight(i);
                top = options.TopHeight(i);
                integration_top = min(top, options.AtmosphereTopHeight(i));

                if top <= bottom
                    error('Top of atmosphere must exceed bottom');
                end
                if integration_top <= bottom
                    continue
                end

                % Calculate spherical-wave Rytov variance
                u = @(h) (h-bottom) ./ (top-bottom);                        % normalised altitude
                integrand = @(h) cn2(TurbulenceModel,h,...
                    'GroundStationAltitude',bottom) .* ...
                    (h-bottom).^(5/6) .* (1-u(h)) .^(5/6);

                hA = TurbulenceModel.heights(1);                            % Integration segmentation into regions of atmosphere (break points)
                hB = TurbulenceModel.heights(2);
                hC = TurbulenceModel.heights(3);
        
                breaks = unique(sort([ ...
                    bottom, ...
                    bottom+5*hA, ...
                    bottom+10*hA, ...
                    5*hB, ...
                    10*hC, ...
                    20*hC, ...
                    integration_top]));
        
                breaks = breaks(breaks >= bottom & breaks <= integration_top);
                integral_value = 0;
        
                for j = 1:numel(breaks)-1
                    integral_value = integral_value + ...
                        integral(integrand,breaks(j),breaks(j+1), ...
                            'RelTol',1e-8, ...
                            'AbsTol',1e-20);
                end
        
                beta0(i) = 2.25 * k^(7/6) * ...
                    secd(90-elevation(i))^(11/6) * ...
                    integral_value;
                
                % Aperture averaging
                d = sqrt((k .* receiver_diameter^2) ./ (4 .* link_length));
                T1 = (0.49.*beta0(i)^2)  ./  (1 + 0.18.*d(i)^2 + 0.56.*beta0(i).^(12/5)).^(7/6);
                T2 = (0.51.*beta0(i).^2)  ./  (1 + 0.90.*d(i).^2 + 0.69*beta0(i).^(12/5)).^(5/6);
    
                % Calculate aperture-averaged scintillation index
                scint_index(i) = exp(T1+T2)-1;

                % Calculate log amplitude variance for a spherical wave
                log_var(i) = 0.25 .* log(scint_index(i) + 1);
                scint_efficiency(i) = exp(-log_var(i));
            end
        end
  
        %% Calculate AO efficiencies
        function [AO_spatial_efficiency, uncorrected_mode_efficiency, corrected_mode_efficiency, spatial_phase_variance] = compute_AO_spatial_efficiency(TurbulenceModel, max_zernike_correction, r0, receiver_diameter)
            arguments
                TurbulenceModel (1,1) environment.TurbulenceModel
                max_zernike_correction (1,1) double {mustBeInteger, mustBePositive}     % Number of corrected Zernike modes
                r0 double {mustBeFinite, mustBePositive}                                % Fried parameter
                receiver_diameter (1,1) double {mustBePositive}                         % m
            end

            % Initialise outputs
            corrected_mode_efficiency = ones(size(r0));
            spatial_phase_variance = zeros(size(r0));


            % Set the Zernike coefficient dependent on the correction
            % (ignoring piston), Check this against paper
            switch max_zernike_correction
                case 0
                    zernike_coefficient = 1.0299;                           % AO OFF and no tip or tilt
                case 1
                    zernike_coefficient = 0.5820;                           % Tilt correction
                case 2
                    zernike_coefficient = 0.1340;                           % Tip-tilt correction
                case 3
                    zernike_coefficient = 0.1110;                           % Tip-tilt and defocus correction
                case 4
                    zernike_coefficient = 0.0880;
                case 5
                    zernike_coefficient = 0.0648;
                case 6
                    zernike_coefficient = 0.0587;
                case 7
                    zernike_coefficient = 0.0525;
                case 8
                    zernike_coefficient = 0.0463;
                case 9
                    zernike_coefficient = 0.0401;
                otherwise
                    zernike_coefficient = 0.294 .* max_zernike_correction .^(-sqrt(3)/2);   % Valid for large J
            end

            % Calculate the spatial phase variance for uncorrected modes
            spatial_phase_variance = zernike_coefficient .* (receiver_diameter ./ r0).^(5/3);
            uncorrected_mode_efficiency = exp(-spatial_phase_variance);     %Efficiency contribution from uncorrected higher-order modes

            % Calculate the total AO spatial efficiency - currently assumes
            % perfect correction on desirted Zernike modes
            AO_spatial_efficiency = uncorrected_mode_efficiency .* corrected_mode_efficiency; 

        end

        function [AO_temporal_efficiency, temporal_phase_variance] = compute_AO_temporal_efficiency(TurbulenceModel, greenwood_frequency, AO_3dB_freq)
            arguments
                TurbulenceModel (1,1) environment.TurbulenceModel
                greenwood_frequency double  {mustBeReal, mustBeFinite, mustBeNonnegative}
                AO_3dB_freq (1,1) double {mustBeReal, mustBeFinite, mustBePositive}
            end
            temporal_phase_variance = (greenwood_frequency ./ AO_3dB_freq).^(5/3);
            AO_temporal_efficiency = exp(-temporal_phase_variance);         % this is a 1st order servo lag approximation
        end

    end
end

