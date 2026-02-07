import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/constants/app_constants.dart';
import '../../domain/entities/file_item_entity.dart';
import 'package:cached_network_image/cached_network_image.dart';
import '../../../../core/network/mtls_cache_manager.dart';
import '../../../settings/presentation/providers/settings_provider.dart';

class FileGridItemWidget extends StatelessWidget {
  final FileItemEntity item;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final VoidCallback? onDoubleTap; // Added to match list view behavior
  final bool isSelected;
  final bool isSelectionMode;
  final ValueChanged<bool?>? onSelected;

  const FileGridItemWidget({
    super.key,
    required this.item,
    this.onTap,
    this.onLongPress,
    this.onDoubleTap,
    this.isSelected = false,
    this.isSelectionMode = false,
    this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final settingsProvider = context.read<SettingsProvider>();
    final serverUrl = settingsProvider.serverUrl;

    return InkWell(
      onTap: isSelectionMode ? () => onSelected?.call(!isSelected) : onTap,
      onLongPress: onLongPress,
      onDoubleTap: onDoubleTap,
      child: Stack(
        children: [
           Card(
             clipBehavior: Clip.antiAlias,
             elevation: 2,
             child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: item.isDirectory
                      ? Container(
                          color: theme.colorScheme.secondaryContainer.withOpacity(0.3),
                          child: Icon(
                            Icons.folder, 
                            size: 60, 
                            color: theme.colorScheme.secondary
                          ),
                        )
                      : _buildThumbnail(serverUrl, theme),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4.0, vertical: 4.0),
                  color: theme.colorScheme.surface,
                  child: Text(
                    item.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
            ),
           ),
          if (isSelected || isSelectionMode)
            Positioned(
              right: 8,
              top: 8,
              child: Container(
                decoration: BoxDecoration(
                  color: theme.colorScheme.surface.withOpacity(0.7),
                  shape: BoxShape.circle,
                ),
                child: Checkbox(
                  value: isSelected,
                  onChanged: onSelected,
                  shape: const CircleBorder(),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildThumbnail(String serverUrl, ThemeData theme) {
    final imageExtensions = ['.jpg', '.jpeg', '.png', '.gif', '.webp', '.bmp'];
    final isImage = imageExtensions.any(
        (ext) => item.name.toLowerCase().endsWith(ext));

    if (!isImage) {
        return Container(
          color: theme.colorScheme.surfaceVariant,
          child: Icon(Icons.insert_drive_file, size: 40, color: theme.colorScheme.onSurfaceVariant),
        );
    }
    
    // Construct the URL. 
    // Note: serverUrl currently comes as http://IP:PORT. 
    // MTLSClient will handle the connection upgrade.
    final imageUrl = '$serverUrl/api/thumbnail?path=${Uri.encodeComponent(item.path)}';
    
    return CachedNetworkImage(
      imageUrl: imageUrl,
      cacheManager: MTLSCacheManager(),
      fit: BoxFit.cover,
      placeholder: (context, url) => Container(
        color: theme.colorScheme.surfaceVariant,
        child: const Center(child: Icon(Icons.image, size: 30, color: Colors.grey)),
      ),
      errorWidget: (context, url, error) => Container(
        color: theme.colorScheme.errorContainer,
        child: Icon(Icons.broken_image, color: theme.colorScheme.error),
      ),
      memCacheWidth: 200, // Optimize memory usage
    );
  }
}
