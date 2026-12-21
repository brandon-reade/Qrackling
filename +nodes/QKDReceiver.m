classdef (Abstract) QKDReceiver
% QKDReceiver
%
% Abstract base class for all QKD receiver architectures.
% Subclasses must define and validate the detector module used for
% photon detection and signal processing.
%
% Syntax:
% receiver = nodes.QKDReceiver()

    properties
        % detector - (1,1) object representing the receiver's detection module
        detector = []

        % AO system which can be included
        adaptive_optics (1,1) components.AOSystem

        % Whether the received quantum channel is coupled into single-mode fibre.
        qkd_smf_coupled (1,1) logical = false
        qkd_smf_coupling_ratio double {mustBeScalarOrEmpty} = []            % ~1.03 optimal for 0.3 obscuration ratio, based on doi: 10.1038/s41534-026-01358-0

        % Average SMF mode-matching efficiency
        qkd_smf_mode_matching_efficiency double {mustBeScalarOrEmpty, mustBeInRange(qkd_smf_mode_matching_efficiency, 0, 1)} = []

    end
end