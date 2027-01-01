import Foundation

/// The one question the app asks its picture helper, and the only thing that passes between them.
@objc(AlliesPictureFetching)
nonisolated protocol PictureFetching {
    /// Answers with a small square JPEG, or with why there is none.
    func fetch(_ address: String, reply: @escaping @Sendable (_ picture: Data?, _ problem: String?) -> Void)
}
