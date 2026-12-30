import AppKit
import PluckCore

/// Formulas as LaTeX, for whoever has downloaded the model. It runs in a copy of Pluck that ends with its answer, and the
/// 300 MB it needs go with it.
enum FormulaReader {
    static var isHere: Bool { Parcel.formulas.isHere }
    struct Failure: LocalizedError { var errorDescription: String? }

    /// Read the ordinary way as well: History's rules look for words and passwords, and LaTeX can spell them so that nobody finds them.
    static func result(_ image: CGImage, model: Model, language: Language) async throws -> Result {
        async let plain = Reader.shared.read(image, model: model, language: language, codes: false)
        let formula = try await read(image)
        var result = try await plain
        result.formula = formula
        return result
    }

    private static func read(_ image: CGImage) async throws -> String {
        guard let program = Bundle.main.executableURL, let picture = MacReader.packed(image) else { return "" }
        let process = Process(), input = Pipe(), output = Pipe(), givenUp = Once()
        process.executableURL = program
        process.arguments = ["--formula", Parcel.formulas.folder.path]
        (process.standardInput, process.standardOutput, process.standardError) = (input, output, FileHandle.nullDevice)
        let answer: String? = await withTaskCancellationHandler {
            await withCheckedContinuation { done in
                DispatchQueue.global(qos: .userInitiated).async {
                    guard Parcel.formulas.canBeTrusted() else {
                        Task { @MainActor in ReaderDownload.formulas.spoiled() }
                        return done.resume(returning: nil)
                    }
                    _ = fcntl(input.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
                    guard givenUp.first(), (try? process.run()) != nil else { return done.resume(returning: nil) }
                    let end = DispatchWorkItem { if process.isRunning { process.terminate() } }
                    DispatchQueue.global().asyncAfter(deadline: .now() + 20, execute: end)
                    try? input.fileHandleForWriting.write(contentsOf: picture)
                    try? input.fileHandleForWriting.close()
                    let said = (try? output.fileHandleForReading.readToEnd()) ?? Data()
                    process.waitUntilExit()
                    end.cancel()
                    // Read from files that changed meanwhile, it could say anything.
                    done.resume(returning: process.terminationStatus == 0 && Parcel.formulas.canBeTrusted() ? String(decoding: said, as: UTF8.self) : nil)
                }
            }
        } onCancel: { if !givenUp.first(), process.isRunning { process.terminate() } }
        try Task.checkCancellation()
        guard let answer else { throw Failure(errorDescription: isHere ? "Try again, or select only the equation" : "Download it again in Settings, Text") }
        return answer
    }

    /// `Pluck --formula folder`: a picture comes in, its LaTeX goes out, and it ends.
    @MainActor static func run(_ folder: String) -> Never {
        MacReader.endWithPluck()
        guard let data = try? FileHandle.standardInput.readToEnd(), let image = ImageFile.load(data) else { exit(1) }
        do {
            try FileHandle.standardOutput.write(contentsOf: Data(FormulaModel(folder: URL(fileURLWithPath: folder)).read(image).utf8))
            exit(0)
        } catch {
            FileHandle.standardError.write(Data("\(error.localizedDescription)\n".utf8))
            exit(1)
        }
    }
}
