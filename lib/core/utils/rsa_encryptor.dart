import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

/// Pure-Dart RFC 8017 RSAES-PKCS1-v1_5 public-key encryptor for Bilibili's
/// official `/x/passport-login/web/key` PEM public key.
class RsaEncryptor {
  RsaEncryptor._();

  static String encryptPkcs1Base64(String pemPublicKey, String plaintext) {
    final (:modulus, :exponent) = _parseSpkiPem(pemPublicKey);
    final msg = Uint8List.fromList(utf8.encode(plaintext));
    final keyLen = (modulus.bitLength + 7) >> 3;
    if (msg.length > keyLen - 11) {
      throw ArgumentError('Plaintext too long for RSA key size ($keyLen bytes)');
    }

    // EM = 0x00 || 0x02 || PS (non-zero random bytes) || 0x00 || M
    final psLen = keyLen - msg.length - 3;
    final rng = Random.secure();
    final em = Uint8List(keyLen);
    em[0] = 0x00;
    em[1] = 0x02;
    for (int i = 0; i < psLen; i++) {
      em[2 + i] = rng.nextInt(255) + 1;
    }
    em[2 + psLen] = 0x00;
    em.setRange(3 + psLen, keyLen, msg);

    final mInt = _bytesToBigInt(em);
    final cInt = mInt.modPow(exponent, modulus);
    final cipherBytes = _bigIntToFixedBytes(cInt, keyLen);
    return base64Encode(cipherBytes);
  }

  static ({BigInt modulus, BigInt exponent}) _parseSpkiPem(String pem) {
    final clean = pem
        .replaceAll('-----BEGIN PUBLIC KEY-----', '')
        .replaceAll('-----END PUBLIC KEY-----', '')
        .replaceAll(RegExp(r'\s+'), '');
    final der = base64Decode(clean);
    final reader = _Asn1Reader(der);

    // SubjectPublicKeyInfo ::= SEQUENCE { algorithm SEQUENCE, subjectPublicKey BIT STRING }
    reader.expectTag(0x30);
    reader.readLength();
    // Skip AlgorithmIdentifier SEQUENCE
    reader.expectTag(0x30);
    final algLen = reader.readLength();
    reader.skip(algLen);
    // BIT STRING wrapping RSAPublicKey SEQUENCE
    reader.expectTag(0x03);
    reader.readLength();
    reader.readByte(); // unused bits byte (0x00)
    // RSAPublicKey ::= SEQUENCE { modulus INTEGER, publicExponent INTEGER }
    reader.expectTag(0x30);
    reader.readLength();
    final nBytes = reader.readIntegerBytes();
    final eBytes = reader.readIntegerBytes();
    return (modulus: _bytesToBigInt(nBytes), exponent: _bytesToBigInt(eBytes));
  }

  static BigInt _bytesToBigInt(Uint8List bytes) {
    var result = BigInt.zero;
    for (final b in bytes) {
      result = (result << 8) | BigInt.from(b);
    }
    return result;
  }

  static Uint8List _bigIntToFixedBytes(BigInt value, int length) {
    final out = Uint8List(length);
    var v = value;
    for (int i = length - 1; i >= 0; i--) {
      out[i] = (v & BigInt.from(0xFF)).toInt();
      v >>= 8;
    }
    return out;
  }
}

class _Asn1Reader {
  final Uint8List data;
  int offset = 0;

  _Asn1Reader(this.data);

  int readByte() => data[offset++];

  void expectTag(int tag) {
    final actual = readByte();
    if (actual != tag) {
      throw FormatException('Unexpected ASN.1 tag: 0x${actual.toRadixString(16)}');
    }
  }

  int readLength() {
    final first = readByte();
    if (first < 0x80) return first;
    final numBytes = first & 0x7F;
    int length = 0;
    for (int i = 0; i < numBytes; i++) {
      length = (length << 8) | readByte();
    }
    return length;
  }

  void skip(int n) {
    offset += n;
  }

  Uint8List readIntegerBytes() {
    expectTag(0x02);
    final len = readLength();
    final slice = data.sublist(offset, offset + len);
    offset += len;
    return slice;
  }
}
