/// 日期时间工具类
/// 
/// 提供日期时间相关的实用方法，如格式化、解析等
class DateTimeUtils {
  /// 私有构造函数
  DateTimeUtils._();
  
  /// 格式化ISO日期字符串为用户友好格式
  /// 
  /// [isoDateString] ISO格式的日期字符串
  /// [format] 格式类型，默认为完整格式
  /// 
  /// 返回格式化后的日期字符串，解析失败时返回空字符串
  static String formatIsoDate(
    String? isoDateString, {
    DateFormat format = DateFormat.full,
  }) {
    if (isoDateString == null || isoDateString.isEmpty) return '';
    
    try {
      final dateTime = DateTime.parse(isoDateString);
      return formatDateTime(dateTime, format: format);
    } catch (e) {
      return '';
    }
  }
  
  /// 格式化DateTime对象
  /// 
  /// [dateTime] DateTime对象
  /// [format] 格式类型，默认为完整格式
  /// 
  /// 返回格式化后的日期字符串
  static String formatDateTime(
    DateTime dateTime, {
    DateFormat format = DateFormat.full,
  }) {
    switch (format) {
      case DateFormat.dateOnly:
        return '${dateTime.year}-${_padZero(dateTime.month)}-${_padZero(dateTime.day)}';
      case DateFormat.timeOnly:
        return '${_padZero(dateTime.hour)}:${_padZero(dateTime.minute)}';
      case DateFormat.short:
        return '${_padZero(dateTime.month)}-${_padZero(dateTime.day)} '
               '${_padZero(dateTime.hour)}:${_padZero(dateTime.minute)}';
      case DateFormat.medium:
        return '${dateTime.year}-${_padZero(dateTime.month)}-${_padZero(dateTime.day)} '
               '${_padZero(dateTime.hour)}:${_padZero(dateTime.minute)}';
      case DateFormat.full:
        return '${dateTime.year}-${_padZero(dateTime.month)}-${_padZero(dateTime.day)} '
               '${_padZero(dateTime.hour)}:${_padZero(dateTime.minute)}:${_padZero(dateTime.second)}';
    }
  }
  
  /// 获取相对时间描述（例如：刚刚、1分钟前、2小时前等）
  /// 
  /// [dateTime] 目标时间
  /// [baseTime] 基准时间，默认为当前时间
  /// 
  /// 返回相对时间描述
  static String getRelativeTime(DateTime dateTime, {DateTime? baseTime}) {
    baseTime ??= DateTime.now();
    final difference = baseTime.difference(dateTime);
    
    if (difference.isNegative) {
      return '未来时间';
    }
    
    if (difference.inSeconds < 60) {
      return '刚刚';
    } else if (difference.inMinutes < 60) {
      return '${difference.inMinutes}分钟前';
    } else if (difference.inHours < 24) {
      return '${difference.inHours}小时前';
    } else if (difference.inDays < 7) {
      return '${difference.inDays}天前';
    } else if (difference.inDays < 30) {
      final weeks = (difference.inDays / 7).floor();
      return '$weeks周前';
    } else if (difference.inDays < 365) {
      final months = (difference.inDays / 30).floor();
      return '$months个月前';
    } else {
      final years = (difference.inDays / 365).floor();
      return '$years年前';
    }
  }
  
  /// 判断两个日期是否在同一天
  /// 
  /// [date1] 第一个日期
  /// [date2] 第二个日期
  /// 
  /// 返回是否在同一天
  static bool isSameDay(DateTime date1, DateTime date2) {
    return date1.year == date2.year &&
           date1.month == date2.month &&
           date1.day == date2.day;
  }
  
  /// 判断日期是否为今天
  /// 
  /// [date] 要检查的日期
  /// 
  /// 返回是否为今天
  static bool isToday(DateTime date) {
    return isSameDay(date, DateTime.now());
  }
  
  /// 判断日期是否为昨天
  /// 
  /// [date] 要检查的日期
  /// 
  /// 返回是否为昨天
  static bool isYesterday(DateTime date) {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    return isSameDay(date, yesterday);
  }
  
  /// 补零辅助方法
  static String _padZero(int number) {
    return number.toString().padLeft(2, '0');
  }
}

/// 日期格式枚举
enum DateFormat {
  /// 仅日期（YYYY-MM-DD）
  dateOnly,
  /// 仅时间（HH:MM）
  timeOnly,
  /// 短格式（MM-DD HH:MM）
  short,
  /// 中等格式（YYYY-MM-DD HH:MM）
  medium,
  /// 完整格式（YYYY-MM-DD HH:MM:SS）
  full,
}
