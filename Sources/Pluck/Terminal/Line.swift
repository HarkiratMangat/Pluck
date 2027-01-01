import Foundation

/// What the command and the open app say to each other, one message after the other, over a socket that only this person's own
/// programs on this Mac can reach. It is a file, and nothing of it goes onto a network.
final class Line: @unchecked Sendable {  // Written to on `queue` only, and read by one thread.
    private let socket: Int32, queue = DispatchQueue(label: "pluck.line")
    private static let most = 64 << 20

    init(_ socket: Int32) {
        self.socket = socket
        var on: Int32 = 1, wait = timeval(tv_sec: 10, tv_usec: 0)
        setsockopt(socket, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        // Whoever stops listening must not hold anything up.
        setsockopt(socket, SOL_SOCKET, SO_SNDTIMEO, &wait, socklen_t(MemoryLayout<timeval>.size))
    }
    deinit { close(socket) }

    /// In the folder that macOS keeps for this person alone. Each edition of Pluck has its own.
    static let place: String = {
        var room = [CChar](repeating: 0, count: 1024)
        confstr(_CS_DARWIN_USER_DIR, &room, room.count)
        return String(cString: room) + Place.folder.replacingOccurrences(of: " ", with: "-").lowercased() + ".command"
    }()

    private static func address<T>(_ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T? {
        var a = sockaddr_un()
        a.sun_family = sa_family_t(AF_UNIX)
        let path = Array(place.utf8)
        guard path.count < MemoryLayout.size(ofValue: a.sun_path) else { return nil }
        withUnsafeMutableBytes(of: &a.sun_path) { $0.copyBytes(from: path) }
        return withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) } }
    }

    /// Nil when Pluck isn't open.
    static func reach() -> Line? {
        let s = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0 else { return nil }
        guard address({ connect(s, $0, $1) }) == 0 else { close(s); return nil }
        return Line(s)
    }

    /// A socket to wait at, unless another Pluck does already.
    static func wait() -> Int32? {
        if reach() != nil { return nil }
        unlink(place)
        let s = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
        guard s >= 0 else { return nil }
        guard address({ bind(s, $0, $1) }) == 0, chmod(place, 0o600) == 0, listen(s, 8) == 0 else { close(s); return nil }
        _ = fcntl(s, F_SETFD, FD_CLOEXEC)
        return s
    }

    func send(_ message: [String: Any]) {
        guard let body = try? JSONSerialization.data(withJSONObject: message) else { return }
        let length = UInt32(body.count)
        queue.async { [socket] in
            let all = withUnsafeBytes(of: length.littleEndian) { Data($0) } + body
            all.withUnsafeBytes { bytes in
                var sent = 0
                while sent < bytes.count {
                    let n = Darwin.send(socket, bytes.baseAddress! + sent, bytes.count - sent, 0)
                    if n <= 0 { shutdown(socket, SHUT_RDWR); return }
                    sent += n
                }
            }
        }
    }
    /// After everything that was sent before.
    func hangUp() { queue.async { [socket] in _ = shutdown(socket, SHUT_RDWR) } }

    /// Waits for the next message. Nil once the other side is gone.
    func next() -> [String: Any]? {
        guard let head = read(4) else { return nil }
        let length = head.enumerated().reduce(0) { $0 | Int($1.element) << (8 * $1.offset) }
        guard length <= Self.most, let body = read(length) else { return nil }
        return (try? JSONSerialization.jsonObject(with: body)) as? [String: Any]
    }
    private func read(_ count: Int) -> Data? {
        var all = Data(), piece = [UInt8](repeating: 0, count: min(count, 1 << 16))
        while all.count < count {
            let n = recv(socket, &piece, min(piece.count, count - all.count), 0)
            if n < 0, errno == EINTR { continue }
            if n <= 0 { return nil }
            all.append(contentsOf: piece[0..<n])
        }
        return all
    }

    // MARK: Who is on the other side

    /// The same person, or nobody. macOS says who it is, so it can't be made up.
    var isOwn: Bool { var user = uid_t.max, group = gid_t.max; return getpeereid(socket, &user, &group) == 0 && user == getuid() }
    /// With the number macOS gives every program only once. Its process number alone is given out again after it has ended.
    var program: Program? {
        var token = audit_token_t(), size = socklen_t(MemoryLayout<audit_token_t>.size)
        return getsockopt(socket, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0 ? Program(token: token) : nil
    }
}

struct Program: @unchecked Sendable {
    let token: audit_token_t
    var pid: pid_t { pid_t(bitPattern: token.val.5) }
    /// Still the very same one, and not another that was given its number.
    var isStillThere: Bool {
        var token = token, path = [CChar](repeating: 0, count: 4096)
        return proc_pidpath_audittoken(&token, &path, UInt32(path.count)) > 0
    }
}
