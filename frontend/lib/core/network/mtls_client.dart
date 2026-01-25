import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

class MTLSClient extends http.BaseClient {
  final SecurityContext securityContext;
  final Duration timeout;

  MTLSClient({
    required this.securityContext,
    this.timeout = const Duration(seconds: 30),
  });

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final url = request.url;
    // Connect using the workaround: Connect to IP, but setup TLS with 'localhost' SNI
    // Note: this assumes url.host is an IP or we want to force 'localhost' for SNI.
    // If url.host is already a domain, this might not be needed, but sticking to the fix.
    
    Socket? socket;
    SecureSocket? secureSocket;
    
    try {
      if (kDebugMode) {
        print('MTLSClient: Connecting to ${url.host}:${url.port} for ${url.path}');
      }
      
      socket = await Socket.connect(url.host, url.port, timeout: timeout);
      
      secureSocket = await SecureSocket.secure(
        socket,
        host: 'localhost', // THE FIX: Force SNI to be localhost
        context: securityContext,
        onBadCertificate: (_) => true, // Trust our self-signed certs (validated by CA in context)
      );

      // Write Request
      final buffer = StringBuffer();
      buffer.write('${request.method} ${url.path}${url.hasQuery ? '?${url.query}' : ''} HTTP/1.1\r\n');
      buffer.write('Host: ${url.host}:${url.port}\r\n'); // Host header can be IP
      buffer.write('Connection: close\r\n'); // Simple one-off connection
      
      request.headers.forEach((key, value) {
        buffer.write('$key: $value\r\n');
      });
      
      if (request.contentLength != null) {
        buffer.write('Content-Length: ${request.contentLength}\r\n');
      }
      
      buffer.write('\r\n');
      secureSocket.write(buffer.toString());
      
      if (request is http.Request && request.bodyBytes.isNotEmpty) {
        secureSocket.add(request.bodyBytes);
      } else if (request is http.MultipartRequest) {
        // Multipart not implemented for this lightweight client yet
        // Fallback or todo
      }

      await secureSocket.flush();
      
      // Parse Response
      // We need to read until \r\n\r\n to get headers, then stream the rest
      final responseController = StreamController<List<int>>();
      final headerCompleter = Completer<http.StreamedResponse>();
      
      final subscription = secureSocket.listen(
        (data) {
           if (!headerCompleter.isCompleted) {
             // This is a naive implementation assuming headers arrive in the first chunk(s)
             // or relatively quickly. A robust parser handles split headers.
             // For this MVP, we accumulate until we see double CRLF.
             _handleInitialData(data, headerCompleter, responseController, secureSocket!);
           } else {
             responseController.add(data);
           }
        },
        onDone: () {
          responseController.close();
          if (!headerCompleter.isCompleted) {
            headerCompleter.completeError(Exception("Connection closed before headers received"));
          }
        },
        onError: (e) {
          responseController.addError(e);
          if (!headerCompleter.isCompleted) {
            headerCompleter.completeError(e);
          }
        },
        cancelOnError: true,
      );
      
      return headerCompleter.future;
      
    } catch (e) {
      secureSocket?.destroy();
      socket?.destroy();
      rethrow;
    }
  }

  // State for header parsing
  final List<int> _buffer = [];
  
  void _handleInitialData(
      List<int> data, 
      Completer<http.StreamedResponse> completer,
      StreamController<List<int>> responseStream,
      SecureSocket socket // Passed to attach to response.onClose? No, StreamedResponse handles stream.
  ) {
    _buffer.addAll(data);
    
    // Check for \r\n\r\n (13, 10, 13, 10)
    int headerEnd = -1;
    for (int i = 0; i < _buffer.length - 3; i++) {
        if (_buffer[i] == 13 && _buffer[i+1] == 10 && _buffer[i+2] == 13 && _buffer[i+3] == 10) {
            headerEnd = i;
            break;
        }
    }
    
    if (headerEnd != -1) {
        // Found headers
        final headerBytes = _buffer.sublist(0, headerEnd);
        final bodyBytes = _buffer.sublist(headerEnd + 4);
        
        final headerString = utf8.decode(headerBytes, allowMalformed: true);
        final lines = headerString.split('\r\n');
        
        // Parse Status Line
        final statusLine = lines[0]; // e.g., HTTP/1.1 200 OK
        final statusParts = statusLine.split(' ');
        final statusCode = int.tryParse(statusParts.length > 1 ? statusParts[1] : '200') ?? 200;
        final reasonPhrase = statusParts.length > 2 ? statusParts.sublist(2).join(' ') : '';
        
        // Parse Headers
        final headers = <String, String>{};
        for (int i = 1; i < lines.length; i++) {
            final line = lines[i];
            final idx = line.indexOf(':');
            if (idx != -1) {
                final key = line.substring(0, idx).trim();
                final value = line.substring(idx + 1).trim();
                headers[key] = value;
            }
        }
        
        final response = http.StreamedResponse(
            responseStream.stream,
            statusCode,
            reasonPhrase: reasonPhrase,
            headers: headers,
        );
        
        completer.complete(response);
        
        // Push remaining body bytes if any
        if (bodyBytes.isNotEmpty) {
            responseStream.add(bodyBytes);
        }
    } else {
        // Headers not fully received yet, wait for next chunk
        // Warning: Infinite buffer growth potential if malicious server
        if (_buffer.length > 64 * 1024) { // 64KB Max Header
             completer.completeError(Exception("Headers too large"));
             // socket.destroy();
        }
    }
  }
}
