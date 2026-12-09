import MetalKit

final class mglSetDisplayWarpCommand: mglCommand {
    private let warp: mglDisplayWarp?

    init?(commandInterface: mglCommandInterface, device: MTLDevice) {
        guard let enabled = commandInterface.readUInt32() else { return nil }
        if enabled != 0 {
            guard let (vertices, count) = commandInterface.readVertices(device: device, extraVals: 2),
                  count > 0, count.isMultiple(of: 3) else { return nil }
            warp = mglDisplayWarp(vertices: vertices, count: count)
        } else {
            warp = nil
        }
        super.init()
    }

    override func doNondrawingWork(logger: mglLogger, view: MTKView,
        depthStencilState: mglDepthStencilState, colorRenderingState: mglColorRenderingState,
        renderer: mglRenderer2, deg2metal: inout simd_float4x4,
        targetPresentationTimestamp: CFTimeInterval?) -> Bool {
        if let warp {
            let size = view.drawableSize
            guard size.width > 0, size.height > 0,
                  warp.prepareScene(width: Int(size.width), height: Int(size.height),
                      format: view.colorPixelFormat, logger: logger) != nil else { return false }
        }
        renderer.displayWarp = warp
        return true
    }
}

// One mesh per window. The scene pass keeps its original pixel format,
// depth/stencil attachments and coordinate transform. The output pass uses
// clip coordinates, linear sampling and an opaque black surround.
final class mglDisplayWarp {
    private let vertices: MTLBuffer
    private let count: Int
    private var scene: MTLTexture?
    private var pipeline: MTLRenderPipelineState?

    init(vertices: MTLBuffer, count: Int) {
        self.vertices = vertices
        self.count = count
    }

    func prepareScene(width: Int, height: Int, format: MTLPixelFormat, logger: mglLogger) -> MTLTexture? {
        if let scene, scene.width == width, scene.height == height,
           scene.pixelFormat == format { return scene }
        let device = vertices.device
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format,
            width: width, height: height, mipmapped: false)
        descriptor.usage = [.renderTarget, .shaderRead]
        descriptor.storageMode = .private
        guard let texture = device.makeTexture(descriptor: descriptor),
              let library = device.makeDefaultLibrary() else {
            logger.error(component: "mglDisplayWarp", details: "Could not allocate warp resources.")
            return nil
        }
        let desc = bltTexturePipelineStateDescriptor(colorPixelFormat: format,
            depthPixelFormat: .invalid, stencilPixelFormat: .invalid, library: library)
        desc.colorAttachments[0].isBlendingEnabled = false
        desc.fragmentFunction = library.makeFunction(name: "fragment_displayWarp")
        do {
            pipeline = try device.makeRenderPipelineState(descriptor: desc)
        } catch {
            logger.error(component: "mglDisplayWarp", details: error.localizedDescription)
            return nil
        }
        scene = texture
        return texture
    }

    func encode(commandBuffer: MTLCommandBuffer, destination: MTLTexture) -> Bool {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = destination
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 1)
        pass.colorAttachments[0].storeAction = .store
        guard let scene, let pipeline,
              let encoder = commandBuffer.makeRenderCommandEncoder(descriptor: pass) else { return false }
        var identity = matrix_identity_float4x4
        encoder.setRenderPipelineState(pipeline)
        encoder.setVertexBuffer(vertices, offset: 0, index: 0)
        encoder.setVertexBytes(&identity, length: MemoryLayout<float4x4>.stride, index: 1)
        encoder.setFragmentTexture(scene, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: count)
        encoder.endEncoding()
        return true
    }
}
