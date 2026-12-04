function report = mglDemoOutputWarp(framesPerMode)
% Windowed demo of explicit full-frame texture warping on one Metal display.
% report = mglDemoOutputWarp();          % animate all three modes
% report = mglDemoOutputWarp(3);         % quick smoke test
% Runs with no mgl window open. Uses default device coordinates [-1,1].
% The demo compares offscreen RGBA pixels and returns onscreen flush records.
% The explicit scene and display flushes make this a prototype timing measure.

if nargin < 1, framesPerMode = 60; end
validateattributes(framesPerMode, {'numeric'}, {'scalar','integer','positive','finite'});
if ~isempty(mglGetParam('activeSockets'))
    error('mgl:warp:window', 'Close the existing mgl window before starting the demo.');
end
width = 512;
height = 256;
mglOpen(0, width, height);
cleanup = onCleanup(@() mglClose()); %#ok<NASGU>
blank = zeros(height, width, 4, 'single');
scene = mglMetalCreateTexture(blank, 0, 0, 0); % nearest for exact identity check
capture = mglMetalCreateTexture(blank, 0, 0, 0);

% Source coordinates are top-down. Destination device coordinates are y-up.
[u,v] = meshgrid(0:1/16:1, 0:1/8:1);
uv = [u(:), v(:)];
identity = [2*uv(:,1)-1, 1-2*uv(:,2)];
idx = reshape(1:numel(u), size(u));
a = idx(1:end-1,1:end-1); b = idx(1:end-1,2:end);
c = idx(2:end,2:end);     d = idx(2:end,1:end-1);
faces = [a(:) d(:) c(:); a(:) c(:) b(:)];
curved = identity;
curved(:,2) = 0.45*identity(:,2) + 0.25*(1-identity(:,1).^2);

% Hold the scene fixed while comparing the three ways of displaying it.
drawScene(scene, 0);
names = {'ordinary','identity','curved'};
images = cell(1,3);
for mode = 1:3
    mglMetalSetRenderTarget(capture);
    drawOutput(mode, scene, identity, curved, uv, faces);
    images{mode} = mglMetalReadTexture(capture);
end
reference = images{1};
assert(any(reference(:,:,1) > 0.9, 'all') && any(reference(:,:,1) < 0.1, 'all'), ...
    'Reference frame is missing stimulus detail.');
report.identityMaxError = max(abs(reference(:)-images{2}(:)));
assert(report.identityMaxError == 0, 'Identity mesh differs from reference (max error %g).', report.identityMaxError);
% At x=0 the synthetic warp lifts the white fixation cross by 0.25 device units.
col = width/2;
row = round((1-0.25)*height/2);
assert(images{3}(row,col,1) > 0.9 && reference(row,col,1) < 0.9, ...
    'Curved mesh did not place the fixation cross at the expected position.');
fprintf('Identity RGBA max error: %g. Curved fixation check passed.\n', report.identityMaxError);

for mode = 1:3
    fprintf('Displaying %s mode.\n', names{mode});
    flushes = cell(1,framesPerMode);
    for frame = 1:framesPerMode
        phase = 2*pi*(frame-1)/framesPerMode;
        drawScene(scene, phase);
        mglMetalSetRenderTarget();
        flushes{frame} = drawOutput(mode, scene, identity, curved, uv, faces);
    end
    report.flushes.(names{mode}) = [flushes{:}];
end
end

function drawScene(scene, phase)
mglMetalSetRenderTarget(scene);
mglClearScreen(0.05);
ticks = -0.75:0.25:0.75;
edge = 0.95*ones(size(ticks));
mglMetalLines([ticks -edge], [-edge ticks], [ticks edge], [edge ticks], 0.01, [0.4 0.4 0.4]');
mglFillRect(-0.88,  0.85, [0.10 0.12], [1 0 0]);
mglFillRect( 0.88,  0.85, [0.10 0.12], [0 1 0]);
mglFillRect(-0.88, -0.85, [0.10 0.12], [0 0 1]);
mglFillRect( 0.88, -0.85, [0.10 0.12], [1 1 0]);
mglMetalLines([-0.06 0], [0 -0.10], [0.06 0], [0 0.10], 0.025, [1 1 1]');
mglFillOval(0.72*cos(phase), 0.46*sin(phase), [0.045 0.09], [1 0 1]);
mglFlush();
end

function flush = drawOutput(mode, scene, identity, curved, uv, faces)
mglClearScreen(0);
switch mode
    case 1
        mglMetalBltTexture(scene, [0 0 2 2]);
    case 2
        mglMetalBltTextureMesh(scene, identity, uv, faces);
    case 3
        mglMetalBltTextureMesh(scene, curved, uv, faces);
end
flush = mglFlush();
end
