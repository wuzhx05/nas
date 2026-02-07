import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:photo_view/photo_view.dart';
import 'package:provider/provider.dart';

import '../../../../config/app_config.dart';
import '../../../../core/network/mtls_cache_manager.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/file_item_entity.dart';

class PhotoViewerScreen extends StatefulWidget {
  final FileItemEntity item;

  const PhotoViewerScreen({
    super.key,
    required this.item,
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.read<SettingsProvider>();
    // Construct the URL. Assuming the Preview API follows the pattern /api/preview?path=...
    // We base it on the serverUrl from settings.
    final String serverUrl = settingsProvider.serverUrl;
    
    // Ensure serverUrl doesn't end with / if we are appending /api... 
    // But usually serverUrl might be http://ip:port.
    // If we look at how FileGridItemWidget might use it (it wasn't fully visible but likely constructs urls similarly).
    // AppConfig.baseUrl logic: 'https://$_customServerAddress:$_customServerPort'
    
    // Let's assume serverUrl is the base host+port.
    
    // Constructing the full URL for the image preview
    // Note: Verify if path needs encoding. usually query parameters should be encoded.
    final String imageUrl = '$serverUrl/api/preview?path=${Uri.encodeComponent(widget.item.path)}';

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          widget.item.name,
          style: const TextStyle(color: Colors.white),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Download Original',
            onPressed: () {
               // TODO: Implement download logic or return result to caller
               ScaffoldMessenger.of(context).showSnackBar(
                 const SnackBar(content: Text('Download not implemented in viewer yet')),
               );
            },
          ),
        ],
      ),
      body: PhotoView(
        imageProvider: CachedNetworkImageProvider(
          imageUrl,
          cacheManager: MTLSCacheManager(),
        ),
        heroAttributes: PhotoViewHeroAttributes(tag: widget.item.path),
        loadingBuilder: (context, event) => Center(
          child: CircularProgressIndicator(
            value: event == null
                ? null
                : event.cumulativeBytesLoaded / (event.expectedTotalBytes ?? 1),
            color: Colors.white,
          ),
        ),
        errorBuilder: (context, error, stackTrace) => Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.broken_image, color: Colors.white, size: 50),
              const SizedBox(height: 8),
              Text(
                'Failed to load image',
                style: const TextStyle(color: Colors.white70),
              ),
            ],
          ),
        ),
        backgroundDecoration: const BoxDecoration(color: Colors.black),
      ),
    );
  }
}
