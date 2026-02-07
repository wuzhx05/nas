import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import '../services/security_service.dart';

class MTLSCacheManager extends CacheManager {
  static const key = 'mtlsImages';
  
  static final MTLSCacheManager _instance = MTLSCacheManager._();

  factory MTLSCacheManager() {
    return _instance;
  }

  MTLSCacheManager._() : super(
    Config(
      key,
      stalePeriod: const Duration(days: 7),
      maxNrOfCacheObjects: 1000,
      repo: JsonCacheInfoRepository(databaseName: key),
      fileService: HttpFileService(
        httpClient: SecurityService.instance.getHttpClient(),
      ),
    ),
  );

  /// Clear all cached images (thumbnails + previews)
  Future<void> clearAllCache() async {
    await emptyCache();
  }
}
