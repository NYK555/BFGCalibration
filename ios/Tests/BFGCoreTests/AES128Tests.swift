import XCTest
@testable import BFGCore

/// AES-128 用 NIST FIPS-197 标准向量验证。
final class AES128Tests: XCTestCase {
    func testNISTFIPS197Vector() {
        // FIPS-197 Appendix C.1
        let key = Hex.decode("000102030405060708090A0B0C0D0E0F")
        let plaintext = Hex.decode("00112233445566778899AABBCCDDEEFF")
        let expected = Hex.decode("69C4E0D86A7B0430D8CDB78070B4C55A")
        let result = AES128.encryptBlock(plaintext, key: key)
        XCTAssertEqual(Hex.encode(result), Hex.encode(expected))
    }

    func testNISTSP80038ASingleBlock() {
        // NIST SP 800-38A F.1.1 ECB-AES128.Encrypt, block 1
        let key = Hex.decode("2B7E151628AED2A6ABF7158809CF4F3C")
        let plaintext = Hex.decode("6BC1BEE22E409F96E93D7E117393172A")
        let expected = Hex.decode("3AD77BB40D7A3660A89ECAF32466EF97")
        let result = AES128.encryptBlock(plaintext, key: key)
        XCTAssertEqual(Hex.encode(result), Hex.encode(expected))
    }

    func testNISTSP80038ASingleBlock2() {
        // NIST SP 800-38A F.1.1 ECB-AES128.Encrypt, block 2
        let key = Hex.decode("2B7E151628AED2A6ABF7158809CF4F3C")
        let plaintext = Hex.decode("AE2D8A571E03AC9C9EB76FAC45AF8E51")
        let expected = Hex.decode("F5D3D58503B9699DE785895A96FDBAAF")
        let result = AES128.encryptBlock(plaintext, key: key)
        XCTAssertEqual(Hex.encode(result), Hex.encode(expected))
    }

    func testZeroKeyZeroBlock() {
        let key = [UInt8](repeating: 0, count: 16)
        let plaintext = [UInt8](repeating: 0, count: 16)
        let expected = Hex.decode("66E94BD4EF8A2C3B884CFA59CA342B2E")
        let result = AES128.encryptBlock(plaintext, key: key)
        XCTAssertEqual(Hex.encode(result), Hex.encode(expected))
    }

    func testAllOnesKey() {
        let key = [UInt8](repeating: 0xFF, count: 16)
        let plaintext = [UInt8](repeating: 0x00, count: 16)
        let expected = Hex.decode("A1F6258C877D5FCD8964484538BFC92C")
        let result = AES128.encryptBlock(plaintext, key: key)
        XCTAssertEqual(Hex.encode(result), Hex.encode(expected))
    }
}
