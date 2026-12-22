import 'dart:convert';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

final _hexSegmentPattern = RegExp(r'^[0-9a-fA-F]{64}$');

/// Encrypts a plain password with the 96-character Heyoung login challenge.
///
/// Format: `[0..32)` UTF-8 passphrase, `[32..64)` hex salt (16 bytes),
/// `[64..96)` hex IV (16 bytes). Uses PBKDF2-HMAC-SHA1 (1000 iterations,
/// 32-byte key) and AES-256-CBC with PKCS7 padding.
String encryptHeyoungPassword(String plainPassword, String enckey) {
  if (enckey.length != 96) {
    throw const FormatException('Invalid challenge length.');
  }
  if (!enckey.codeUnits.every((unit) => unit < 0x80)) {
    throw const FormatException(
      'Challenge must contain only ASCII characters.',
    );
  }
  final hexTail = enckey.substring(32);
  if (!_hexSegmentPattern.hasMatch(hexTail)) {
    throw const FormatException('Challenge salt/IV must be valid hex.');
  }

  final passphrase = utf8.encode(enckey.substring(0, 32));
  final salt = _decodeHex(enckey.substring(32, 64));
  final iv = _decodeHex(enckey.substring(64, 96));

  final derivator = PBKDF2KeyDerivator(HMac(SHA1Digest(), 64))
    ..init(Pbkdf2Parameters(salt, 1000, 32));
  final key = derivator.process(Uint8List.fromList(passphrase));

  final cipher =
      PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))..init(
        true,
        PaddedBlockCipherParameters<CipherParameters, CipherParameters>(
          ParametersWithIV<KeyParameter>(KeyParameter(key), iv),
          null,
        ),
      );

  final encrypted = cipher.process(
    Uint8List.fromList(utf8.encode(plainPassword)),
  );
  return base64Encode(encrypted);
}

Uint8List _decodeHex(String hex) {
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}
