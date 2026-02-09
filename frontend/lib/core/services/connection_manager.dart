import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../../config/app_config.dart';
import 'security_service.dart';

/// 连接模式
enum ConnectionMode {
  /// 局域网直连 (最快)
  lan,

  /// IPv6 直连 (次快，跨网络)
  ipv6,

  /// 中转服务器 (保底，带宽受限)
  relay,

  /// 未确定
  unknown,
}

/// 服务器网络信息（从 /api/network-info 获取）
class ServerNetworkInfo {
  final List<String> ipv6Addresses;
  final List<String> ipv4Addresses;
  final String hostname;
  final int serverPort;

  ServerNetworkInfo({
    required this.ipv6Addresses,
    required this.ipv4Addresses,
    required this.hostname,
    required this.serverPort,
  });

  factory ServerNetworkInfo.fromJson(Map<String, dynamic> json) {
    return ServerNetworkInfo(
      ipv6Addresses: List<String>.from(json['ipv6_addresses'] ?? []),
      ipv4Addresses: List<String>.from(json['ipv4_addresses'] ?? []),
      hostname: json['hostname'] ?? 'unknown',
      serverPort: json['server_port'] ?? 8443,
    );
  }
}

/// 连接候选测试结果
class _TestResult {
  final String url;
  final ConnectionMode mode;
  final int priority;
  final bool success;
  final int latencyMs;

  _TestResult({
    required this.url,
    required this.mode,
    required this.priority,
    required this.success,
    required this.latencyMs,
  });
}

/// 智能连接管理器
///
/// 自动检测并选择最佳的连接方式：
/// 1. 局域网直连 — 同一 WiFi/LAN，延迟最低、带宽最高
/// 2. IPv6 直连 — 跨网络直达，不受中转带宽限制
/// 3. 中转服务器 — 通过 FRP 等中转，带宽受限但最稳定
///
/// 使用方法：
///   1. 在 Provider 中注册
///   2. 在首次连接成功后调用 initialize()
///   3. UI 观察 currentMode / latencyMs 等状态
class ConnectionManager with ChangeNotifier {
  ConnectionMode _currentMode = ConnectionMode.unknown;
  String? _effectiveBaseUrl;
  int _latencyMs = -1;
  bool _isEvaluating = false;
  Timer? _periodicTimer;
  ServerNetworkInfo? _lastNetworkInfo;
  List<_TestResult> _lastResults = [];

  // ── 公开 Getters ────────────────────────────────

  /// 当前连接模式
  ConnectionMode get currentMode => _currentMode;

  /// 当前连接延迟 (ms)，-1 表示未测量
  int get latencyMs => _latencyMs;

  /// 是否正在评估连接
  bool get isEvaluating => _isEvaluating;

  /// 最近获取的服务器网络信息
  ServerNetworkInfo? get serverNetworkInfo => _lastNetworkInfo;

  /// 实际使用的 baseUrl（动态选定 > 配置值）
  String get effectiveBaseUrl =>
      _effectiveBaseUrl ?? AppConfig.instance.configuredBaseUrl;

  /// 上次评估所有候选的结果（供调试/UI 展示）
  List<Map<String, dynamic>> get lastResultsSummary {
    return _lastResults.map((r) {
      return {
        'url': r.url,
        'mode': r.mode.name,
        'success': r.success,
        'latencyMs': r.latencyMs,
      };
    }).toList();
  }

  /// 连接模式的显示名称
  String get modeDisplayName {
    switch (_currentMode) {
      case ConnectionMode.lan:
        return '局域网';
      case ConnectionMode.ipv6:
        return 'IPv6直连';
      case ConnectionMode.relay:
        return '中转';
      case ConnectionMode.unknown:
        return '检测中';
    }
  }

  // ── 生命周期 ────────────────────────────────────

  /// 初始化连接管理器，开始评估最佳连接
  ///
  /// 应在首次 health check 成功后调用
  Future<void> initialize() async {
    await evaluateConnections();
    // 每 5 分钟重新评估（IPv6 地址/网络环境可能变化）
    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(
      const Duration(minutes: 5),
      (_) => evaluateConnections(),
    );
  }

  /// 手动触发重新评估（如用户切换网络后）
  Future<void> reevaluate() async {
    _effectiveBaseUrl = null;
    AppConfig.instance.clearDynamicBaseUrl();
    _currentMode = ConnectionMode.unknown;
    _latencyMs = -1;
    notifyListeners();
    await evaluateConnections();
  }

  // ── 核心逻辑 ────────────────────────────────────

  /// 评估所有可用连接并选择最佳
  Future<void> evaluateConnections() async {
    if (_isEvaluating) return;
    _isEvaluating = true;
    notifyListeners();

    try {
      final client = SecurityService.instance.getHttpClient();
      final currentUrl =
          _effectiveBaseUrl ?? AppConfig.instance.configuredBaseUrl;

      // 步骤1：通过当前连接获取服务器网络信息
      final networkInfo = await _fetchNetworkInfo(client, currentUrl);
      _lastNetworkInfo = networkInfo;

      // 步骤2：构建候选列表
      final candidates = <_Candidate>[];

      if (networkInfo != null) {
        final port = networkInfo.serverPort;

        // 局域网候选 (优先级 1)
        for (final addr in networkInfo.ipv4Addresses) {
          candidates.add(_Candidate(
            url: 'https://$addr:$port',
            mode: ConnectionMode.lan,
            priority: 1,
          ));
        }

        // IPv6 候选 (优先级 2)
        for (final addr in networkInfo.ipv6Addresses) {
          candidates.add(_Candidate(
            url: 'https://[$addr]:$port',
            mode: ConnectionMode.ipv6,
            priority: 2,
          ));
        }
      }

      // 中转/当前配置作为保底 (优先级 3)
      final configuredUrl = AppConfig.instance.configuredBaseUrl;
      candidates.add(_Candidate(
        url: configuredUrl,
        mode: _detectModeFromUrl(configuredUrl),
        priority: 3,
      ));

      // 步骤3：并发测试所有候选（超时 5 秒）
      final results = await Future.wait(
        candidates.map((c) => _testCandidate(client, c)),
      );
      _lastResults = results;

      // 步骤4：选择最佳（成功 → 优先级 → 延迟）
      final successful = results.where((r) => r.success).toList();
      successful.sort((a, b) {
        if (a.priority != b.priority) return a.priority - b.priority;
        return a.latencyMs - b.latencyMs;
      });

      if (successful.isNotEmpty) {
        final best = successful.first;
        _effectiveBaseUrl = best.url;
        _currentMode = best.mode;
        _latencyMs = best.latencyMs;
        AppConfig.instance.setDynamicBaseUrl(best.url);

        if (kDebugMode) {
          print('ConnectionManager: 已选择 ${best.mode.name} '
              '(${best.url}, ${best.latencyMs}ms)');
          for (final r in successful) {
            print(
                '  ${r.mode.name}: ${r.url} → ${r.latencyMs}ms ${r.success ? "✓" : "✗"}');
          }
        }
      }
    } catch (e) {
      if (kDebugMode) {
        print('ConnectionManager: 评估失败: $e');
      }
    } finally {
      _isEvaluating = false;
      notifyListeners();
    }
  }

  // ── 内部方法 ────────────────────────────────────

  /// 通过当前连接获取服务器网络信息
  Future<ServerNetworkInfo?> _fetchNetworkInfo(
      http.Client client, String baseUrl) async {
    try {
      final response = await client
          .get(Uri.parse('$baseUrl/api/network-info'))
          .timeout(const Duration(seconds: 8));

      if (response.statusCode == 200) {
        return ServerNetworkInfo.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>);
      }
    } catch (e) {
      if (kDebugMode) {
        print('ConnectionManager: 获取 network-info 失败: $e');
      }
    }
    return null;
  }

  /// 测试单个候选连接的可达性和延迟
  Future<_TestResult> _testCandidate(
      http.Client client, _Candidate candidate) async {
    try {
      final stopwatch = Stopwatch()..start();
      final response = await client
          .get(Uri.parse('${candidate.url}/health'))
          .timeout(const Duration(seconds: 5));
      stopwatch.stop();

      return _TestResult(
        url: candidate.url,
        mode: candidate.mode,
        priority: candidate.priority,
        success: response.statusCode >= 200 && response.statusCode < 300,
        latencyMs: stopwatch.elapsedMilliseconds,
      );
    } catch (e) {
      return _TestResult(
        url: candidate.url,
        mode: candidate.mode,
        priority: candidate.priority,
        success: false,
        latencyMs: 99999,
      );
    }
  }

  /// 从 URL 推断连接模式
  ConnectionMode _detectModeFromUrl(String url) {
    try {
      final uri = Uri.parse(url);
      final host = uri.host;

      if (host.contains(':')) return ConnectionMode.ipv6;
      if (_isPrivateIPv4(host)) return ConnectionMode.lan;

      return ConnectionMode.relay;
    } catch (_) {
      return ConnectionMode.unknown;
    }
  }

  /// 判断是否为私有 IPv4 地址
  bool _isPrivateIPv4(String host) {
    if (host == 'localhost' || host == '127.0.0.1') return true;
    final parts = host.split('.');
    if (parts.length != 4) return false;

    final first = int.tryParse(parts[0]) ?? 0;
    final second = int.tryParse(parts[1]) ?? 0;

    switch (first) {
      case 10:
        return true;
      case 172:
        return second >= 16 && second <= 31;
      case 192:
        return second == 168;
      default:
        return false;
    }
  }

  @override
  void dispose() {
    _periodicTimer?.cancel();
    super.dispose();
  }
}

/// 内部候选数据类
class _Candidate {
  final String url;
  final ConnectionMode mode;
  final int priority;

  _Candidate({
    required this.url,
    required this.mode,
    required this.priority,
  });
}
