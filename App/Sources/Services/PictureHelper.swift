import Foundation

/// Asks the picture helper, a separate small program inside Allies, for the picture at an address.
/// Allies itself has no right to go online, and the helper has no way to see Allies' people.
nonisolated enum PictureHelper {
    struct Problem: Error { let text: String }

    static func picture(at address: String) async throws(Problem) -> Data {
        let connection = NSXPCConnection(serviceName: "io.github.taniaque.allies.pictures")
        connection.remoteObjectInterface = NSXPCInterface(with: (any PictureFetching).self)
        connection.resume()
        defer { connection.invalidate() }
        let answer = await withCheckedContinuation { (done: CheckedContinuation<Result<Data, Problem>, Never>) in
            // Exactly one of the two is called.
            let helper = connection.remoteObjectProxyWithErrorHandler { _ in
                done.resume(returning: .failure(Problem(text: "Allies’ picture helper did not answer.")))
            } as? any PictureFetching
            guard let helper else {
                done.resume(returning: .failure(Problem(text: "Allies’ picture helper is missing.")))
                return
            }
            helper.fetch(address) { picture, problem in
                done.resume(returning: picture.map(Result.success)
                    ?? .failure(Problem(text: problem ?? "There is no picture at this address.")))
            }
        }
        return try answer.get()
    }
}
