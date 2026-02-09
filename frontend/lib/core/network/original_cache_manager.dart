import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../services/security_service.dart';

/// Separate cache manager for original (full-resolution) images.
/// Uses a smaller max object count since originals are much larger.
class OriginalCacheManager extends CacheManager {
  static const key = 'originalImages';

  static final OriginalCacheManager _instance = OriginalCacheManager._();

  factory OriginalCacheManager() {
    return _instance;
  }

  OriginalCacheManager._()
      : super(
          Config(
            key,
            stalePeriod: const Duration(days: 14),
            maxNrOfCacheObjects: 200,
            repo: JsonCacheInfoRepository(databaseName: key),
            fileService: HttpFileService(
              httpClient: SecurityService.instance.getHttpClient(),
            ),
          ),
        );

  /// Clear all cached original images
  Future<void> clearAllCache() async {
    await emptyCache();
  }
}
