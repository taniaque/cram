import AlliesCore
import Foundation

/// The only part of Allies that goes online. It fetches one picture from an address and hands back a
/// small square copy. It runs in a box of its own, with no way to Allies' people or any other file.
private final class PictureService: NSObject, NSXPCListenerDelegate, PictureFetching {
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection connection: NSXPCConnection) -> Bool {
        connection.exportedInterface = NSXPCInterface(with: (any PictureFetching).self)
        connection.exportedObject = self
        connection.resume()
        return true
    }

    func fetch(_ address: String, reply: @escaping @Sendable (Data?, String?) -> Void) {
        let url = URL(string: address)
        guard let url, PictureAddress.refusal(url) == nil else {
            reply(nil, PictureAddress.refusal(url))
            return
        }
        PictureDownload(reply: reply).start(url)
    }
}

/// One download, which ends as soon as it is no longer a picture of a sensible size.
/// The session calls it on one queue, one call after the other.
private final class PictureDownload: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    private let reply: @Sendable (Data?, String?) -> Void
    private var data = Data()
    private var problem: String?

    init(reply: @escaping @Sendable (Data?, String?) -> Void) {
        self.reply = reply
    }

    func start(_ url: URL) {
        // Nothing is kept: no cookies, no store on disk, no sign-ins.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        configuration.urlCredentialStorage = nil
        configuration.timeoutIntervalForResource = 20
        configuration.tlsMinimumSupportedProtocolVersion = .TLSv12
        let session = URLSession(configuration: configuration, delegate: self, delegateQueue: nil)
        session.dataTask(with: url).resume()
        session.finishTasksAndInvalidate()
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        problem = PictureAddress.refusal(request.url)
        completionHandler(problem == nil ? request : nil)
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        let answer = response as? HTTPURLResponse
        if problem == nil {
            if answer?.statusCode != 200 {
                problem = "The site did not give the picture (\(answer?.statusCode ?? 0))."
            } else if answer?.mimeType?.hasPrefix("image/") != true {
                problem = "This address leads to a page and not to a picture. Give the picture's own address."
            } else if response.expectedContentLength > PictureAddress.largest {
                problem = "The picture is too large."
            }
        }
        completionHandler(problem == nil ? .allow : .cancel)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive part: Data) {
        data.append(part)
        if data.count > PictureAddress.largest {
            problem = "The picture is too large."
            dataTask.cancel()
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        if let problem {
            reply(nil, problem)
        } else if error != nil {
            reply(nil, "The site did not answer.")
        } else if let picture = PhotoData.square(data) {
            reply(picture, nil)
        } else {
            reply(nil, "This is not a picture Allies can read.")
        }
    }
}

private let service = PictureService()
private let listener = NSXPCListener.service()
listener.delegate = service
listener.resume()
