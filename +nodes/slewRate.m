function omega = slewRate(t_s, los)
    % Angular speed of a line of sight.
    % t_s: Nx1 time in seconds
    % los: Nx3 unit-vector samples in one fixed frame.

    t_s = t_s(:);
    assert(size(los, 1) == numel(t_s) && size(los, 2) == 3 && ...
        numel(t_s) >= 2 && all(isfinite(t_s)) && all(diff(t_s) > 0) && ...
        all(isfinite(los), 'all'), ...
        'Expected matching finite time samples and Nx3 LOS vectors.');

    los_norm = vecnorm(los, 2, 2);
    assert(all(los_norm > 0), 'LOS vectors must be nonzero.');
    los = los ./ los_norm;

    dlos_dt = [gradient(los(:,1), t_s), ...
               gradient(los(:,2), t_s), ...
               gradient(los(:,3), t_s)];

    omega = vecnorm(dlos_dt, 2, 2).';  % rad/s
end