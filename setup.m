% setup.m - Add project paths to MATLAB path
% Run this once before using the pipeline.

projectRoot = fileparts(mfilename('fullpath'));
addpath(fullfile(projectRoot, 'lib'));
fprintf('MRCP_Viewer paths added successfully.\n');
