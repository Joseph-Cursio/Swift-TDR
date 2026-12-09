import Foundation
import Security
// item add|read SERVICE: SecItemAdd or SecItemCopyMatching on a generic password, file-based keychain, interaction allowed.
let mode = CommandLine.arguments[1], service = CommandLine.arguments[2]
var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                            kSecAttrAccount as String: "a"]
if mode == "add" {
    query[kSecValueData as String] = Data("v".utf8)
    print("SecItemAdd", SecItemAdd(query as CFDictionary, nil))
} else {
    query[kSecReturnData as String] = true
    var item: CFTypeRef?
    print("SecItemCopyMatching", SecItemCopyMatching(query as CFDictionary, &item))
}
