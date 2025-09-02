/// 应用程序异常基类
/// 
/// 所有自定义异常都应该继承此类，以便统一处理错误信息
abstract class AppException implements Exception {
  /// 错误消息
  final String message;
  
  /// 错误代码（可选）
  final String? code;
  
  /// 创建应用程序异常
  const AppException(this.message, {this.code});
  
  @override
  String toString() => 'AppException: $message${code != null ? ' (Code: $code)' : ''}';
}

/// 网络相关异常
class NetworkException extends AppException {
  /// 创建网络异常
  const NetworkException(String message, {String? code}) : super(message, code: code);
  
  @override
  String toString() => 'NetworkException: $message${code != null ? ' (Code: $code)' : ''}';
}

/// 服务器异常
class ServerException extends AppException {
  /// HTTP状态码
  final int? statusCode;
  
  /// 创建服务器异常
  const ServerException(String message, {String? code, this.statusCode}) 
      : super(message, code: code);
  
  @override
  String toString() => 
      'ServerException: $message${statusCode != null ? ' (Status: $statusCode)' : ''}${code != null ? ' (Code: $code)' : ''}';
}

/// 解析异常
class ParseException extends AppException {
  /// 创建解析异常
  const ParseException(String message, {String? code}) : super(message, code: code);
  
  @override
  String toString() => 'ParseException: $message${code != null ? ' (Code: $code)' : ''}';
}

/// 缓存异常
class CacheException extends AppException {
  /// 创建缓存异常
  const CacheException(String message, {String? code}) : super(message, code: code);
  
  @override
  String toString() => 'CacheException: $message${code != null ? ' (Code: $code)' : ''}';
}

/// 文件系统异常
class FileSystemException extends AppException {
  /// 文件路径
  final String? filePath;
  
  /// 创建文件系统异常
  const FileSystemException(String message, {String? code, this.filePath}) 
      : super(message, code: code);
  
  @override
  String toString() => 
      'FileSystemException: $message${filePath != null ? ' (Path: $filePath)' : ''}${code != null ? ' (Code: $code)' : ''}';
}

/// 异常处理工具类
class ExceptionHandler {
  /// 私有构造函数
  ExceptionHandler._();
  
  /// 将通用异常转换为应用程序异常
  static AppException handleException(dynamic error) {
    if (error is AppException) {
      return error;
    }
    
    if (error is NetworkException) {
      return error;
    }
    
    // 处理HTTP相关错误
    final errorMessage = error.toString().toLowerCase();
    
    if (errorMessage.contains('timeout') || 
        errorMessage.contains('connection') ||
        errorMessage.contains('network')) {
      return const NetworkException(
        '网络连接失败，请检查网络设置',
        code: 'NETWORK_ERROR',
      );
    }
    
    if (errorMessage.contains('host') || errorMessage.contains('resolve')) {
      return const NetworkException(
        '无法解析服务器地址',
        code: 'HOST_RESOLUTION_ERROR',
      );
    }
    
    if (errorMessage.contains('certificate') || errorMessage.contains('ssl')) {
      return const NetworkException(
        'SSL证书验证失败',
        code: 'SSL_ERROR',
      );
    }
    
    if (errorMessage.contains('json') || errorMessage.contains('parse')) {
      return const ParseException(
        '数据解析失败',
        code: 'PARSE_ERROR',
      );
    }
    
    // 默认返回通用网络异常
    return NetworkException(
      '未知错误: ${error.toString()}',
      code: 'UNKNOWN_ERROR',
    );
  }
  
  /// 获取用户友好的错误消息
  static String getUserFriendlyMessage(dynamic error) {
    final appException = handleException(error);
    
    switch (appException.runtimeType) {
      case NetworkException:
        return _getNetworkErrorMessage(appException as NetworkException);
      case ServerException:
        return _getServerErrorMessage(appException as ServerException);
      case ParseException:
        return '数据格式错误，请稍后重试';
      case FileSystemException:
        return '文件操作失败';
      default:
        return appException.message;
    }
  }
  
  /// 获取网络错误的友好消息
  static String _getNetworkErrorMessage(NetworkException exception) {
    switch (exception.code) {
      case 'NETWORK_ERROR':
        return '网络连接失败，请检查网络设置';
      case 'HOST_RESOLUTION_ERROR':
        return '无法连接到服务器，请检查服务器地址';
      case 'SSL_ERROR':
        return '安全连接失败';
      default:
        return exception.message;
    }
  }
  
  /// 获取服务器错误的友好消息
  static String _getServerErrorMessage(ServerException exception) {
    if (exception.statusCode != null) {
      switch (exception.statusCode!) {
        case 400:
          return '请求参数错误';
        case 401:
          return '身份验证失败';
        case 403:
          return '没有访问权限';
        case 404:
          return '请求的资源不存在';
        case 500:
          return '服务器内部错误';
        case 502:
          return '网关错误';
        case 503:
          return '服务暂时不可用';
        default:
          return '服务器错误 (${exception.statusCode})';
      }
    }
    return exception.message;
  }
}
