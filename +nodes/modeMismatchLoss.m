function loss = modeMismatchLoss(receiver)
% Calculate the mode mismatch loss as an efficiency when coupling into fibre
%
% Reference for SMF coupling:
% Intermodal quantum key distribution over an 18-km free-space channel
% doi: 10.1038/s41534-026-01358-0

    arguments
        receiver {mustBeA(receiver, ["nodes.Satellite", "nodes.GroundStation"])}
    end

    loss = 1;                                                               % initialise the efficiency = 1 to prevent potential errors when the function is misused
    obscuration_ratio = receiver.telescope.obscuration_ratio;



    %% SMF coupling
    if receiver.qkd_smf_coupled

        % set the coupling ratio
        if ~isempty(receiver.qkd_smf_coupling_ratio)
            coupling_ratio = receiver.qkd_smf_coupling_ratio;
        else
            coupling_ratio = calculate_optimalCouplingRatio(obscuration_ratio);
        end

        loss = calculate_SMFCoupling(obscuration_ratio, coupling_ratio);   % calculate the SMF loss
    end


end

function smf_efficiency = calculate_SMFCoupling(obscuration_ratio, coupling_ratio)
    smf_efficiency = 2 * ( ...
        (exp(-coupling_ratio^2) - exp(-coupling_ratio^2 * obscuration_ratio^2)) ...
        / (coupling_ratio * sqrt(1 - obscuration_ratio^2)) ...
        )^2;
end

function beta = calculate_optimalCouplingRatio(alpha)
    q = alpha^2;
    s = 1 - q;

    % Stationary-point equation, rearranged for numerical stability.
    stationary = @(x) expm1(s * x) / s - 2 * x / (1 + 2 * q * x);

    % The positive optimum lies in this interval for 0 <= alpha < 1.
    x = fzero(stationary, [0.25, 4]);
    beta = sqrt(x);
end