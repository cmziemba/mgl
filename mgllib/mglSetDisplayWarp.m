function results = mglSetDisplayWarp(mesh, socketInfo)
% Configure final-frame geometry correction for one open Metal window.
% mglSetDisplayWarp(mesh) enables/replaces a mesh; mglSetDisplayWarp([]) disables it.
% mesh.xy: N-by-2 destination clip coordinates, (-1,-1) is bottom left.
% mesh.uv: N-by-2 source texture coordinates, (0,0) is top left, (1,1) bottom right.
% mesh.triangles: M-by-3 one-based vertex indices. Outside the mesh is black.
% Call during setup or between frames, before starting a batch. The GPU
% samples the composed onscreen scene with linear filtering on each presentation.
% User-selected offscreen render targets retain their original contents/geometry.
if nargin < 2 || isempty(socketInfo)
    socketInfo = mglGetParam('activeSockets');
end
if ~isscalar(socketInfo)
    error('mgl:warp:window', 'Supply one open Metal window socket.');
end
enabled = ~isequal(mesh, []);
if enabled
    validateattributes(mesh, {'struct'}, {'scalar'});
    validateattributes(mesh.xy, {'single','double'}, {'2d','ncols',2,'nonempty','real','finite','nonsparse'});
    validateattributes(mesh.uv, {'single','double'}, {'size',size(mesh.xy),'real','finite','nonsparse','>=',0,'<=',1});
    validateattributes(mesh.triangles, {'numeric'}, {'2d','ncols',3,'nonempty','integer','real','nonsparse', ...
        'positive','<=',size(mesh.xy,1)});
    if numel(mesh.triangles) > floor(double(intmax('uint32'))/20)
        error('mgl:warp:size','Mesh exceeds the vertex buffer protocol limit.');
    end
    vertices = [single(mesh.xy), zeros(size(mesh.xy,1),1,'single'), single(mesh.uv)];
    order = mesh.triangles.';
    packed = vertices(order(:), :).';
end
% Ask the running renderer, as the bundled stable app may predate this feature.
info = mglInfo(socketInfo);
if ~isfield(info,'commands') || ~isfield(info.commands,'setDisplayWarp')
    error('mgl:warp:version','Rebuild and launch the Metal app with display warp support.');
end
mglSocketWrite(socketInfo, uint16(info.commands.setDisplayWarp));
ackTime = mglSocketRead(socketInfo,'double');
mglSocketWrite(socketInfo,uint32(enabled));
if enabled
    mglSocketWrite(socketInfo,uint32(size(packed,2)));
    mglSocketWrite(socketInfo,packed);
end
results = mglReadCommandResults(socketInfo,ackTime);
if any([results.processedTime] < 0)
    error('mgl:warp:configure','Metal failed to configure the display warp.');
end
end
