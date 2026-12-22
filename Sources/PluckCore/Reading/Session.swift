import COnnx
import Foundation

public struct EngineError: LocalizedError {
    public let message: String
    public var errorDescription: String? { message }
    public init(_ message: String) { self.message = message }
}

/// One loaded ONNX model.
final class Session {
    private let raw: OpaquePointer

    init(path: String, threads: Int) throws {
        var error = [CChar](repeating: 0, count: 512)
        guard let raw = pluck_session_open(path, Int32(threads), &error, error.count) else {
            throw EngineError(String(cString: error))
        }
        self.raw = raw
    }

    deinit { pluck_session_close(raw) }

    func run<T>(_ input: inout [Float], shape: [Int64], _ body: (UnsafePointer<Float>, [Int]) -> T) throws -> T {
        var error = [CChar](repeating: 0, count: 512)
        var tensor = PluckTensor()
        let status = input.withUnsafeMutableBufferPointer {
            pluck_session_run(raw, $0.baseAddress!, shape, shape.count, &tensor, &error, error.count)
        }
        guard status == 0, let data = tensor.data else { throw EngineError(String(cString: error)) }
        defer { pluck_tensor_release(&tensor) }
        let dims = [tensor.shape.0, tensor.shape.1, tensor.shape.2, tensor.shape.3].prefix(tensor.rank).map(Int.init)
        return body(data, dims)
    }
}
