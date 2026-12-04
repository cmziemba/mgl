function results = mglMetalBltTextureMesh(tex, xy, uv, triangles, socketInfo)
% Draw a Metal texture through a triangle mesh on one render target.
% results = mglMetalBltTextureMesh(tex, xy, uv, triangles [, socketInfo])
% xy: N-by-2 destination positions in the current mgl device coordinates.
% uv: N-by-2 normalized texture coordinates, with (0,0) at the top left.
% triangles: M-by-3 one-based row indices into xy and uv, one triangle per row.
% tex: one mglMetalCreateTexture texture. Its sampler settings are honored.
% Uses the existing mglBltTexture Metal command. Call mglFlush to finish.
% With multiple active windows, pass the matching texture and socket explicitly.

if nargin < 5 || isempty(socketInfo)
    socketInfo = mglGetParam('activeSockets');
end
if ~isscalar(socketInfo) || ~isstruct(tex) || ~isscalar(tex)
    error('mgl:mesh:target', 'Supply one texture and one active Metal socket.');
end
validateattributes(tex.textureNumber, {'uint32'}, {'scalar', 'positive'});
validateattributes(xy, {'single','double'}, {'2d','ncols',2,'nonempty','finite','real','nonsparse'});
validateattributes(uv, {'single','double'}, {'size',size(xy),'finite','real','nonsparse'});
validateattributes(triangles, {'numeric'}, {'2d','ncols',3,'nonempty','real','integer', ...
    'positive','<=',size(xy,1),'nonsparse'});
vertices = [single(xy), zeros(size(xy,1), 1, 'single'), single(uv)];
order = triangles.';
packed = vertices(order(:), :).'; % XYZUV for each vertex in triangle order.

% Wire format shared with mglMetalBltTexture: sampler, vertices, phase, texture.
setupTime = mglGetSecs();
mglSocketWrite(socketInfo, socketInfo.command.mglBltTexture);
ackTime = mglSocketRead(socketInfo, 'double');
mglSocketWrite(socketInfo, uint32([tex.minMagFilter tex.mipFilter tex.addressMode]));
mglSocketWrite(socketInfo, uint32(size(packed, 2)));
mglSocketWrite(socketInfo, packed);
mglSocketWrite(socketInfo, single(0));
mglSocketWrite(socketInfo, tex.textureNumber);
results = mglReadCommandResults(socketInfo, ackTime, setupTime);
if any([results.processedTime] < 0)
    mglPrivateDisplayProcessingError(socketInfo, results, mfilename);
    error('mgl:mesh:draw', 'Metal failed to draw the texture mesh.');
end
end
