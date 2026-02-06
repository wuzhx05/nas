import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:encrypt/encrypt.dart' as enc;
import 'package:crypto/crypto.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:pointycastle/export.dart' as pc;

import '../network/mtls_client.dart';

class SecurityService {
  static final SecurityService _instance = SecurityService._internal();

  factory SecurityService() {
    return _instance;
  }

  SecurityService._internal();

  static SecurityService get instance => _instance;
  
  SecurityContext? get securityContext => _securityContext;

  final _storage = const FlutterSecureStorage();
  
  // In-memory context
  SecurityContext? _securityContext;
  bool _isConfigured = false;
  
  bool get isConfigured => _isConfigured;

  /// Retrieve raw certificate data (for Isolate usage)
  Future<Map<String, String?>> getCertificates() async {
    return {
      'ca': await _storage.read(key: _kCaCert),
      'cert': await _storage.read(key: _kClientCert),
      'key': await _storage.read(key: _kClientKey),
    };
  }

  // Keys for persistent storage
  static const _kCaCert = 'ca_cert';
  static const _kClientCert = 'client_cert';
  static const _kClientKey = 'client_key';
  static const _kServerUrls = 'server_urls'; // Stores JSON list of available URLs
  static const _kServerUrl = 'server_url'; // Stores the currently selected one

  /// Get list of available server URLs from imported config
  Future<List<String>> getAvailableServerUrls() async {
    final str = await _storage.read(key: _kServerUrls);
    if (str != null) {
      try {
        final List<dynamic> jsonList = json.decode(str);
        return jsonList.cast<String>();
      } catch (e) {
        print("Error parsing server_urls: $e");
      }
    }
    // Fallback
    final single = await _storage.read(key: _kServerUrl);
    if (single != null) return [single];
    return [];
  }

  /// Initialize: Load certs from storage if available
  Future<void> initialize() async {
    try {
      final ca = await _storage.read(key: _kCaCert);
      final clientCert = await _storage.read(key: _kClientCert);
      final clientKey = await _storage.read(key: _kClientKey);

      if (ca != null && clientCert != null && clientKey != null) {
        _securityContext = SecurityContext(withTrustedRoots: true);
        _securityContext!.setTrustedCertificatesBytes(utf8.encode(ca));
        _securityContext!.useCertificateChainBytes(utf8.encode(clientCert));
        _securityContext!.usePrivateKeyBytes(utf8.encode(clientKey));
        _isConfigured = true;
        print("SecurityService: Identity loaded from storage.");
      }
    } catch (e) {
      print("SecurityService: Failed to load stored identity: $e");
      // Fallback: Clear potentially corrupted storage
      await clearIdentity();
    }
  }

  /// Import Identity from .nas-config file
  /// Returns the extracted ServerURLs if successful
  Future<List<String>> importIdentity(String password) async {
    // 1. Pick File
    FilePickerResult? result = await FilePicker.platform.pickFiles();

    if (result != null && result.files.single.path != null) {
      File file = File(result.files.single.path!);
      String content = await file.readAsString();
      
      try {
        final jsonConfig = json.decode(content);
        final saltBase64 = jsonConfig['salt'];
        final ivBase64 = jsonConfig['iv'];
        final ciphertextBase64 = jsonConfig['ciphertext'];
        
        if (saltBase64 == null || ivBase64 == null || ciphertextBase64 == null) {
          throw Exception("Invalid config format");
        }

        // 2. Derive Key (PBKDF2)
        // ... (Key Derivation omitted for brevity, assuming existing logic) 
        final salt = base64.decode(saltBase64);
        final keyImpl = pc.PBKDF2KeyDerivator(pc.HMac(pc.SHA1Digest(), 64)); 
        keyImpl.init(pc.Pbkdf2Parameters(
            Uint8List.fromList(salt), 
            10000, 
            32 
        ));
        final keyBytes = keyImpl.process(Uint8List.fromList(utf8.encode(password)));
        
        final key = enc.Key(keyBytes);
        final iv = enc.IV.fromBase64(ivBase64);
        final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
        
        final decryptedInfo = encrypter.decrypt64(ciphertextBase64, iv: iv);
        
        // 3. Parse Payload
        final payload = json.decode(decryptedInfo);
        
        // Handle both legacy 'serverUrl' and new 'serverUrls'
        List<String> serverUrls = [];
        if (payload['serverUrls'] != null) {
          serverUrls = List<String>.from(payload['serverUrls']);
        } else if (payload['serverUrl'] != null) {
          serverUrls.add(payload['serverUrl']);
        }

        final caCheck = payload['ca'];
        final clientCertCheck = payload['clientCert'];
        final clientKeyCheck = payload['privateKey'];
        
        if (caCheck == null || clientCertCheck == null || clientKeyCheck == null) {
           throw Exception("Decrypted config missing certificate data");
        }

        String parseCertContent(dynamic content) {
          if (content is String) return content;
          if (content is Map && content.containsKey('value')) return content['value'];
          return content.toString();
        }

        final ca = parseCertContent(caCheck);
        final clientCert = parseCertContent(clientCertCheck);
        final clientKey = parseCertContent(clientKeyCheck);

        // 4. Save to Secure Storage
        await _storage.write(key: _kCaCert, value: ca);
        await _storage.write(key: _kClientCert, value: clientCert);
        await _storage.write(key: _kClientKey, value: clientKey);
        
        if (serverUrls.isNotEmpty) {
           await _storage.write(key: _kServerUrls, value: json.encode(serverUrls));
           // Default to first URL if none selected previously
           await _storage.write(key: _kServerUrl, value: serverUrls.first);
        }

        // 5. Load into Context
        await initialize();
        
        return serverUrls; 
      } catch (e) {
        print("Import failed: $e");
        throw Exception("Failed to decrypt or parse config. Wrong password?");
      }
    }
    return [];
  }
  
  Future<void> clearIdentity() async {
    await _storage.delete(key: _kCaCert);
    await _storage.delete(key: _kClientCert);
    await _storage.delete(key: _kClientKey);
    await _storage.delete(key: _kServerUrl);
    await _storage.delete(key: _kServerUrls);
    _securityContext = null;
    _isConfigured = false;
  }

  /// Get HTTP Client
  /// If configured, returns MTLSClient.
  /// If not, currently returns standard http.Client() (for public access if allowed, depends on design)
  /// But since requirement is "mTLS as first line", this might fail for protected endpoints.
  http.Client getHttpClient() {
    if (_isConfigured && _securityContext != null) {
      return MTLSClient(securityContext: _securityContext!);
    }
    // Return standard client if no auth loaded (server will reject handshake)
    return http.Client();
  }
}
