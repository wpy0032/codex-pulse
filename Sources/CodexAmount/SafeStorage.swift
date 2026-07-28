import Foundation
import CommonCrypto
import Security

/// 解密 Electron/Chromium `safeStorage`（"v10" 前缀）加密的数据。
/// 密钥来自钥匙串中某个通用条目，经 PBKDF2-HMAC-SHA1(salt=saltysalt, 1003, 16B) 派生，
/// 再以 AES-128-CBC（IV = 16 个 0x20 空格）解密，去除 PKCS7 填充。
enum SafeStorage {
    enum Failure: LocalizedError {
        case keychainMissing(String)
        case notEncrypted
        case decryptFailed

        var errorDescription: String? {
            switch self {
            case .keychainMissing(let service):
                return "钥匙串中找不到 \(service)，或应用无权访问。"
            case .notEncrypted:
                return "数据不是 safeStorage(v10) 格式。"
            case .decryptFailed:
                return "safeStorage 解密失败。"
            }
        }
    }

    /// 从钥匙串读取指定 service 的通用密码值（原始 bytes）。
    /// 注意：跨应用读取他人条目时，系统可能弹窗请求授权。
    static func keychainSecret(service: String) throws -> Data {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess, let data = item as? Data else {
            throw Failure.keychainMissing(service)
        }
        return data
    }

    /// 用给定的钥匙串密码解密 v10 密文。
    static func decrypt(_ encrypted: Data, keychainSecret secret: Data) throws -> Data {
        guard encrypted.count > 3,
              encrypted.prefix(3) == Data("v10".utf8) else {
            throw Failure.notEncrypted
        }
        let ciphertext = encrypted.subdata(in: 3..<encrypted.count)
        let key = try pbkdf2(secret: secret)
        let iv = Data(repeating: 0x20, count: kCCBlockSizeAES128)
        return try aes128CBCDecrypt(ciphertext: ciphertext, key: key, iv: iv)
    }

    /// 便捷：从 `{"type":"Buffer","data":[...]}` JSON 解出密文并解密。
    static func decryptBufferJSON(_ json: Data, service: String) throws -> Data {
        let buffer = try Self.bufferBytes(from: json)
        let secret = try keychainSecret(service: service)
        return try decrypt(buffer, keychainSecret: secret)
    }

    static func bufferBytes(from json: Data) throws -> Data {
        struct BufferBox: Decodable {
            let type: String
            let data: [Int]
        }
        // 有的值本身就是二进制而非 JSON，先尝试 JSON。
        if let box = try? JSONDecoder().decode(BufferBox.self, from: json), box.type == "Buffer" {
            return Data(box.data.map { UInt8(truncatingIfNeeded: $0) })
        }
        return json
    }

    private static func pbkdf2(secret: Data) throws -> Data {
        var derived = Data(count: kCCKeySizeAES128)
        let salt = Data("saltysalt".utf8)
        let status = derived.withUnsafeMutableBytes { derivedBytes in
            salt.withUnsafeBytes { saltBytes in
                secret.withUnsafeBytes { secretBytes in
                    CCKeyDerivationPBKDF(
                        CCPBKDFAlgorithm(kCCPBKDF2),
                        secretBytes.bindMemory(to: CChar.self).baseAddress,
                        secret.count,
                        saltBytes.bindMemory(to: UInt8.self).baseAddress,
                        salt.count,
                        CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA1),
                        1003,
                        derivedBytes.bindMemory(to: UInt8.self).baseAddress,
                        kCCKeySizeAES128
                    )
                }
            }
        }
        guard status == kCCSuccess else { throw Failure.decryptFailed }
        return derived
    }

    private static func aes128CBCDecrypt(ciphertext: Data, key: Data, iv: Data) throws -> Data {
        var output = Data(count: ciphertext.count + kCCBlockSizeAES128)
        let outputCapacity = output.count
        var moved = 0
        let status = output.withUnsafeMutableBytes { outBytes in
            ciphertext.withUnsafeBytes { inBytes in
                key.withUnsafeBytes { keyBytes in
                    iv.withUnsafeBytes { ivBytes in
                        CCCrypt(
                            CCOperation(kCCDecrypt),
                            CCAlgorithm(kCCAlgorithmAES),
                            CCOptions(kCCOptionPKCS7Padding),
                            keyBytes.baseAddress, key.count,
                            ivBytes.baseAddress,
                            inBytes.baseAddress, ciphertext.count,
                            outBytes.baseAddress, outputCapacity,
                            &moved
                        )
                    }
                }
            }
        }
        guard status == kCCSuccess else { throw Failure.decryptFailed }
        output.removeSubrange(moved..<output.count)
        return output
    }
}
