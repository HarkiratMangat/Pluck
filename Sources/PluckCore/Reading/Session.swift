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

    /// Several tensors in and out, by name. The results are valid until they are let go.
    func run(_ inputs: [(name: String, value: Value)], _ outputs: [String]) throws -> [Tensor] {
        var error = [CChar](repeating: 0, count: 512), results = [PluckTensor](repeating: PluckTensor(), count: outputs.count)
        let inNames = inputs.map { strdup($0.name)! }, outNames = outputs.map { strdup($0)! }
        defer { (inNames + outNames).forEach { free($0) } }
        let given = zip(inputs, inNames).map { input, name -> PluckInput in
            var p = PluckInput()
            (p.name, p.data, p.is_whole, p.rank) = (UnsafePointer(name), input.value.data, input.value.isWhole ? 1 : 0, input.value.shape.count)
            withUnsafeMutableBytes(of: &p.shape) { $0.bindMemory(to: Int64.self).baseAddress!.update(from: input.value.shape, count: input.value.shape.count) }
            return p
        }
        let names = outNames.map { Optional(UnsafePointer($0)) }
        guard pluck_session_run_many(raw, given, given.count, names, names.count, &results, &error, error.count) == 0 else { throw EngineError(String(cString: error)) }
        return withExtendedLifetime(inputs.map(\.value.owner)) { results.map(Tensor.init) }
    }

    struct Value {
        var data: UnsafeRawPointer, shape: [Int64], isWhole = false
        /// Whatever keeps the memory alive.
        var owner: AnyObject?
    }
    final class Tensor {
        private var raw: PluckTensor
        let shape: [Int64]
        init(_ raw: PluckTensor) {
            self.raw = raw
            shape = withUnsafeBytes(of: raw.shape) { Array($0.bindMemory(to: Int64.self).prefix(raw.rank)) }
        }
        deinit { pluck_tensor_release(&raw) }
        var data: UnsafePointer<Float> { raw.data }
        var value: Value { Value(data: UnsafeRawPointer(raw.data), shape: shape, owner: self) }
    }
}
