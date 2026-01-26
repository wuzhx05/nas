import 'dart:io';
import 'dart:convert';
import 'package:flutter/material.dart';

void main() {
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(home: const MyHomePage());
  }
}

class MyHomePage extends StatefulWidget {
  const MyHomePage({super.key});

  @override
  State<MyHomePage> createState() => _MyHomePageState();
}

class _MyHomePageState extends State<MyHomePage> {
  String _log = 'Press button to connect';

  @override
  void initState() {
    super.initState();
    _connect();
  }

  Future<void> _connect() async {
    setState(() => _log = 'Connecting...');
    try {
      // 1. Load Certs (Hardcoded paths for experiment)
      final certsPath = r'E:\developing program\nas\experimental\certs';
      final caPem = File('$certsPath\\ca_cert.pem').readAsBytesSync();
      final clientCertPem = File('$certsPath\\client_cert.pem').readAsBytesSync();
      final clientKeyPem = File('$certsPath\\client_key_pkcs8.pem').readAsBytesSync();

      // 2. Setup SecurityContext
      // Note: withTrustedRoots: true often loads system certs. 
      // We rely on our CA.
      final context = SecurityContext(withTrustedRoots: true);
      
      try {
        context.setTrustedCertificatesBytes(caPem);
        print("CA loaded");
      } catch(e) {
        print("Error loading CA: $e");
        throw e;
      }

      try {
        context.useCertificateChainBytes(clientCertPem);
        print("Client cert loaded");
      } catch(e) {
        print("Error loading Client Cert: $e");
        throw e;
      }

      try {
         context.usePrivateKeyBytes(clientKeyPem);
         print("Client key loaded");
      } catch(e) {
        print("Error loading Client Key: $e");
        throw e;
      }


      // 3. Create HttpClient
      final client = HttpClient(context: context);
      
      // Allow self-signed via badCertificateCallback ONLY because hostname verification 
      // for 127.0.0.1 might fail if cert CN is localhost but we access via IP.
      // However, my cert has subjectAltName IP:127.0.0.1, so it SHOULD pass.
      // But purely for connection testing (handshake), let's log the callback.
      client.badCertificateCallback = (X509Certificate cert, String host, int port) {
        print('Bad certificate callback for $host: ${cert.subject}');
        return true; 
      };
      
      // 4. Request
      print("Starting Request...");
      final request = await client.getUrl(Uri.parse('https://127.0.0.1:8443/hello'));
      print("Request Established. Getting response...");
      final response = await request.close();
      
      final body = await response.transform(utf8.decoder).join();
      setState(() => _log = 'Status: ${response.statusCode}\nBody: $body');
    } catch (e, stack) {
      print(e);
      print(stack);
      setState(() => _log = 'Error: $e\n$stack');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('mTLS Experiment')),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            ElevatedButton(onPressed: _connect, child: const Text('Connect to 127.0.0.1')),
            const SizedBox(height: 20),
            Expanded(child: SingleChildScrollView(child: Text(_log))),
          ],
        ),
      ),
    );
  }
}
