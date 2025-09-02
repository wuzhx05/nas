import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import '../models/file_item.dart';

class ApiService {
  // For Android emulator, use 10.0.2.2 to access host machine's localhost
  // For real device, use your computer's IP address
  static String get baseUrl {
    if (kIsWeb) {
      // For Web platform
      return 'http://127.0.0.1:8080';  // For Web
    } else if (Platform.isAndroid) {
      // You can change this to your computer's IP address for real device testing
      // Example: 'http://192.168.1.100:8080'
      return 'http://10.0.2.2:8080';  // For Android emulator
    } else {
      return 'http://127.0.0.1:8080';  // For Windows/Desktop
    }
  }
  
  static Future<BrowseResponse> browseFiles({String? path}) async {
    final uri = Uri.parse('$baseUrl/api/browse');
    final queryParams = <String, String>{};
    
    if (path != null && path.isNotEmpty) {
      queryParams['path'] = path;
    }
    
    final finalUri = uri.replace(queryParameters: queryParams);
    
    try {
      final response = await http.get(
        finalUri,
        headers: {
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 10));
      
      if (response.statusCode == 200) {
        final Map<String, dynamic> data = json.decode(response.body);
        return BrowseResponse.fromJson(data);
      } else {
        throw Exception('Failed to browse files: ${response.statusCode}');
      }
    } catch (e) {
      throw Exception('Network error: $e');
    }
  }
  
  static Future<bool> checkServerHealth() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/health'),
        headers: {
          'Content-Type': 'application/json',
        },
      ).timeout(const Duration(seconds: 5));
      
      return response.statusCode == 200;
    } catch (e) {
      return false;
    }
  }
  
  // Get the current API URL for debugging
  static String getCurrentApiUrl() {
    return baseUrl;
  }
}
