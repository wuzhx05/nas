import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:pointycastle/export.dart' as pc;

void main() {
  final content = File(r'e:\developing program\nas\backend\certs\user_identity.nas-config').readAsStringSync();
  final password = '123456';

  try {
    final jsonConfig = json.decode(content);
    final saltBase64 = jsonConfig['salt'];
    final ivBase64 = jsonConfig['iv'];
    final ciphertextBase64 = jsonConfig['ciphertext'];
    
    print('Salt: $saltBase64');
    print('IV: $ivBase64');

    // Key Derivation check
    final salt = base64.decode(saltBase64);
    final keyImpl = pc.PBKDF2KeyDerivator(pc.HMac(pc.SHA1Digest(), 64)); 
    keyImpl.init(pc.Pbkdf2Parameters(
        Uint8List.fromList(salt), 
        10000, 
        32 
    ));
    final keyBytes = keyImpl.process(Uint8List.fromList(utf8.encode(password)));
    print('Derived Key (B64): ${base64.encode(keyBytes)}');
    
    final key = enc.Key(keyBytes);
    final iv = enc.IV.fromBase64(ivBase64);
    final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
    
    final decryptedInfo = encrypter.decrypt64(ciphertextBase64, iv: iv);
    print('Decrypted successfully. Length: ${decryptedInfo.length}');
    print('Start of content: ${decryptedInfo.substring(0, 50)}...');

  } catch (e) {
    print("Decryption failed: $e");
  }
}
