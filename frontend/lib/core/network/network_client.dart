import 'dart:convert';
import 'package:http/http.dart' as http;
import '../error/exceptions.dart';

/// 网络客户端基类
/// 
/// 提供统一的HTTP请求处理，包括错误处理、超时设置、请求头配置等
class NetworkClient {
  /// HTTP客户端实例
  final http.Client _client;
  
  /// 基础URL
  final String baseUrl;
  
  /// 默认请求头
  final Map<String, String> _defaultHeaders;
  
  /// 请求超时时间
  final Duration timeout;
  
  /// 创建网络客户端
  NetworkClient({
    required this.baseUrl,
    this.timeout = const Duration(seconds: 10),
    Map<String, String>? defaultHeaders,
    http.Client? client,
  }) : _client = client ?? http.Client(),
       _defaultHeaders = {
         'Content-Type': 'application/json',
         'Accept': 'application/json',
         ...?defaultHeaders,
       };
  
  /// GET请求
  Future<Map<String, dynamic>> get(
    String endpoint, {
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final response = await _client
          .get(uri, headers: _mergeHeaders(headers))
          .timeout(timeout);
      
      return _handleResponse(response);
    } catch (e) {
      throw ExceptionHandler.handleException(e);
    }
  }
  
  /// POST请求
  Future<Map<String, dynamic>> post(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final response = await _client
          .post(
            uri,
            headers: _mergeHeaders(headers),
            body: body != null ? json.encode(body) : null,
          )
          .timeout(timeout);
      
      return _handleResponse(response);
    } catch (e) {
      throw ExceptionHandler.handleException(e);
    }
  }
  
  /// PUT请求
  Future<Map<String, dynamic>> put(
    String endpoint, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final response = await _client
          .put(
            uri,
            headers: _mergeHeaders(headers),
            body: body != null ? json.encode(body) : null,
          )
          .timeout(timeout);
      
      return _handleResponse(response);
    } catch (e) {
      throw ExceptionHandler.handleException(e);
    }
  }
  
  /// DELETE请求
  Future<Map<String, dynamic>> delete(
    String endpoint, {
    Map<String, String>? queryParameters,
    Map<String, String>? headers,
  }) async {
    try {
      final uri = _buildUri(endpoint, queryParameters);
      final response = await _client
          .delete(uri, headers: _mergeHeaders(headers))
          .timeout(timeout);
      
      return _handleResponse(response);
    } catch (e) {
      throw ExceptionHandler.handleException(e);
    }
  }
  
  /// 检查服务器健康状态
  Future<bool> checkHealth(String healthEndpoint) async {
    try {
      final uri = _buildUri(healthEndpoint);
      final response = await _client
          .get(uri, headers: _defaultHeaders)
          .timeout(const Duration(seconds: 5));
      
      return response.statusCode >= 200 && response.statusCode < 300;
    } catch (e) {
      return false;
    }
  }
  
  /// 构建URI
  Uri _buildUri(String endpoint, [Map<String, String>? queryParameters]) {
    final url = baseUrl + endpoint;
    final uri = Uri.parse(url);
    
    if (queryParameters != null && queryParameters.isNotEmpty) {
      return uri.replace(queryParameters: queryParameters);
    }
    
    return uri;
  }
  
  /// 合并请求头
  Map<String, String> _mergeHeaders(Map<String, String>? additionalHeaders) {
    if (additionalHeaders == null) {
      return Map.from(_defaultHeaders);
    }
    
    return {
      ..._defaultHeaders,
      ...additionalHeaders,
    };
  }
  
  /// 处理HTTP响应
  Map<String, dynamic> _handleResponse(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      try {
        if (response.body.isEmpty) {
          return <String, dynamic>{};
        }
        return json.decode(response.body) as Map<String, dynamic>;
      } catch (e) {
        throw const ParseException('响应数据格式错误');
      }
    } else {
      String errorMessage = '请求失败';
      
      try {
        final errorData = json.decode(response.body) as Map<String, dynamic>;
        errorMessage = errorData['message'] ?? errorMessage;
      } catch (e) {
        // 忽略JSON解析错误，使用默认错误消息
      }
      
      throw ServerException(
        errorMessage,
        statusCode: response.statusCode,
        code: 'HTTP_${response.statusCode}',
      );
    }
  }
  
  /// 释放资源
  void dispose() {
    _client.close();
  }
}
