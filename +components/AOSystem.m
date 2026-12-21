classdef AOSystem
    properties
        f_3dB (1,1) double {mustBePositive} = 100                                   % Hz, 3dB rejection bandwidth / control bandwidth
        max_zernike_correction (1,1) double {mustBeInteger, mustBePositive} = 35    % 'J', number of corrected zernike modes ignoring Piston (e.g. J=2 is tip-tilt)
        ground_wind_speed (1,1) double {mustBeNonnegative} = 5                      % m/s
        peak_wind_speed (1,1) double {mustBeNonnegative} = 30                       % m/s, Bufton jet
        tip_tilt_enabled (1,1) logical = true
        enabled (1,1) logical = true
    end
end