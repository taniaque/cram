import Foundation

/// Asks the picture helper, a separate small program inside Cram, for the picture at an address.
/// Cram itself has no right to go online, and the helper has no way to see Cram's people.
nonisolated enum PictureHelper {
    struct Problem: Error { let text: String }

    static func picture(at address: String) async throws(Problem) -> Data {
        let answer = await withCheckedContinuation { (done: CheckedContinuation<Result<Data, Problem>, Never>) in
            let connection = NSXPCConnection(serviceName: "io.github.taniaque.cram.pictures")
            connection.remoteObjectInterface = NSXPCInterface(with: (any PictureFetching).self)
            connection.resume()
            // Exactly one of the two is called.
            let helper = connection.remoteObjectProxyWithErrorHandler { _ in
                connection.invalidate()
                done.resume(returning: .failure(Problem(text: "Cram’s picture helper did not answer.")))
            } as? any PictureFetching
            guard let helper else {
                connection.invalidate()
                done.resume(returning: .failure(Problem(text: "Cram’s picture helper is missing.")))
                return
            }
            helper.fetch(address) { picture, problem in
                connection.invalidate()
                done.resume(returning: picture.map(Result.success)
                    ?? .failure(Problem(text: problem ?? "There is no picture at this address.")))
            }
        }
        return try answer.get()
    }
}
