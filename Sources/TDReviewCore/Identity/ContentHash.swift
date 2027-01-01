import Crypto
import Foundation

/// SHA-256 hex digests for body hashes (SW-13) and synthetic tree keys (IN-2, ``ArmKey``).
public enum ContentHash {
    /// The digest of the text's UTF-8 bytes.
    public static func sha256(_ text: String) -> String {
        sha256(Data(text.utf8))
    }

    /// The digest of raw bytes, as lowercase hex.
    public static func sha256(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
