import 'dart:async';
import 'dart:io';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:provider/provider.dart';

import '../../../../config/app_config.dart';
import '../../../../core/network/mtls_cache_manager.dart';
import '../../../../core/network/original_cache_manager.dart';
import '../../../settings/presentation/providers/settings_provider.dart';
import '../../domain/entities/file_item_entity.dart';

class PhotoViewerScreen extends StatefulWidget {
  final List<FileItemEntity> galleryItems;
  final int initialIndex;

  const PhotoViewerScreen({
    super.key,
    required this.galleryItems,
    this.initialIndex = 0,
  });

  @override
  State<PhotoViewerScreen> createState() => _PhotoViewerScreenState();
}

class _PhotoViewerScreenState extends State<PhotoViewerScreen> {
  late PageController _pageController;
  late int _currentIndex;
  final Map<int, PhotoViewController> _controllers = {};
  final Map<int, StreamSubscription> _scaleSubscriptions = {};
  final Map<int, double> _baseScales = {};
  final FocusNode _focusNode = FocusNode();
  bool _isZoomed = false;

  // Pull-to-close gesture tracking (via Listener, not GestureDetector)
  int? _dismissPointerId;
  Offset _dismissStartPos = Offset.zero;
  bool _isDismissActive = false;
  double _verticalDragOffset = 0;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
    // 自动获取焦点以接收键盘事件
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _focusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    _focusNode.dispose();
    for (var sub in _scaleSubscriptions.values) {
      sub.cancel();
    }
    for (var controller in _controllers.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _onPageChanged(int index) {
    setState(() {
      _currentIndex = index;
    });
  }

  PhotoViewController _getController(int index) {
    if (!_controllers.containsKey(index)) {
      final controller = PhotoViewController();
      _controllers[index] = controller;
      // 监听缩放状态变化，跟踪 base scale 和 _isZoomed
      _scaleSubscriptions[index] = controller.outputStateStream.listen((state) {
        if (state.scale != null) {
          // 记录初始缩放比例（contained scale）
          _baseScales[index] ??= state.scale!;
          final baseScale = _baseScales[index]!;
          final zoomed = state.scale! > baseScale * 1.05;
          if (index == _currentIndex && zoomed != _isZoomed) {
            setState(() {
              _isZoomed = zoomed;
            });
          }
        }
      });
    }
    return _controllers[index]!;
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is KeyDownEvent) {
      switch (event.logicalKey) {
        case LogicalKeyboardKey.arrowLeft:
        case LogicalKeyboardKey.keyA:
          _previousImage();
          break;
        case LogicalKeyboardKey.arrowRight:
        case LogicalKeyboardKey.keyD:
          _nextImage();
          break;
        case LogicalKeyboardKey.escape:
          Navigator.of(context).pop();
          break;
        case LogicalKeyboardKey.arrowUp:
          _zoomIn();
          break;
        case LogicalKeyboardKey.arrowDown:
          _zoomOut();
          break;
        case LogicalKeyboardKey.digit0:
        case LogicalKeyboardKey.numpad0:
          _resetZoom();
          break;
      }
    }
  }

  void _previousImage() {
    if (_currentIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _nextImage() {
    if (_currentIndex < widget.galleryItems.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  void _zoomIn() {
    final controller = _getController(_currentIndex);
    final currentScale = controller.scale ?? 1.0;
    final newScale = (currentScale * 1.3).clamp(0.01, 10.0);
    controller.scale = newScale;
  }

  void _zoomOut() {
    final controller = _getController(_currentIndex);
    final currentScale = controller.scale ?? 1.0;
    final baseScale = _baseScales[_currentIndex] ?? 1.0;
    final newScale = (currentScale / 1.3).clamp(baseScale, 10.0);
    controller.scale = newScale;
  }

  void _resetZoom() {
    final controller = _getController(_currentIndex);
    final baseScale = _baseScales[_currentIndex];
    controller.updateMultiple(scale: baseScale, position: Offset.zero);
  }

  // ---- Pull-to-close handlers (Listener-based, no gesture arena conflict) ----

  void _onPointerDown(PointerDownEvent event) {
    // 如果已有追踪的指针，取消 dismiss（多指触控场景）
    if (_dismissPointerId != null) {
      _cancelDismiss();
      return;
    }
    if (!_isZoomed) {
      _dismissPointerId = event.pointer;
      _dismissStartPos = event.position;
      _isDismissActive = false;
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    if (event.pointer != _dismissPointerId) return;
    if (_isZoomed) {
      _cancelDismiss();
      return;
    }

    final delta = event.position - _dismissStartPos;

    if (!_isDismissActive) {
      if (delta.distance < 15) return; // 等待足够的移动量
      // 判断：主要向下的垂直拖动才触发 dismiss
      if (delta.dy > 0 && delta.dy.abs() > delta.dx.abs()) {
        _isDismissActive = true;
      } else {
        _dismissPointerId = null;
        return;
      }
    }

    setState(() {
      _verticalDragOffset = delta.dy.clamp(0.0, double.infinity);
    });
  }

  void _onPointerUp(PointerUpEvent event) {
    if (event.pointer != _dismissPointerId) return;
    if (_isDismissActive && _verticalDragOffset > 100) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _verticalDragOffset = 0;
      });
    }
    _dismissPointerId = null;
    _isDismissActive = false;
  }

  void _onPointerCancel(PointerCancelEvent event) {
    if (event.pointer == _dismissPointerId) {
      _cancelDismiss();
    }
  }

  void _cancelDismiss() {
    if (_verticalDragOffset > 0) {
      setState(() {
        _verticalDragOffset = 0;
      });
    }
    _dismissPointerId = null;
    _isDismissActive = false;
  }

  // ---- Scroll wheel zoom with focal point ----

  void _handleScrollZoom(PointerScrollEvent event) {
    final controller = _getController(_currentIndex);
    final oldScale = controller.scale ?? 1.0;
    final baseScale = _baseScales[_currentIndex] ?? 1.0;

    double newScale;
    if (event.scrollDelta.dy > 0) {
      newScale = oldScale / 1.15; // zoom out
    } else {
      newScale = oldScale * 1.15; // zoom in
    }
    newScale = newScale.clamp(baseScale, 10.0);
    if (newScale == oldScale) return;

    // 焦点缩放：让光标指向的图片位置不动
    final RenderBox? box = context.findRenderObject() as RenderBox?;
    if (box != null) {
      final viewportSize = box.size;
      final viewportCenter =
          Offset(viewportSize.width / 2, viewportSize.height / 2);
      final localCursor = box.globalToLocal(event.position);
      final cursorFromCenter = localCursor - viewportCenter;

      final ratio = newScale / oldScale;
      final oldPos = controller.position;
      final newPos =
          cursorFromCenter + (oldPos - cursorFromCenter) * ratio;

      controller.updateMultiple(scale: newScale, position: newPos);
    } else {
      controller.scale = newScale;
    }
  }

  @override
  Widget build(BuildContext context) {
    final settingsProvider = context.read<SettingsProvider>();
    final String serverUrl = settingsProvider.serverUrl;
    final currentItem = widget.galleryItems[_currentIndex];

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
        title: Text(
          '${_currentIndex + 1} / ${widget.galleryItems.length}  ${currentItem.name}',
          style: const TextStyle(color: Colors.white, fontSize: 16),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.download),
            tooltip: 'Download Original',
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Download not implemented in viewer yet')),
              );
            },
          ),
        ],
      ),
      body: KeyboardListener(
        focusNode: _focusNode,
        onKeyEvent: _handleKeyEvent,
        autofocus: true,
        child: Listener(
          onPointerSignal: (event) {
            if (event is PointerScrollEvent) {
              _handleScrollZoom(event);
            }
          },
          onPointerDown: _onPointerDown,
          onPointerMove: _onPointerMove,
          onPointerUp: _onPointerUp,
          onPointerCancel: _onPointerCancel,
          child: AnimatedContainer(
            duration: _verticalDragOffset == 0
                ? const Duration(milliseconds: 200)
                : Duration.zero,
            transform: Matrix4.translationValues(0, _verticalDragOffset, 0),
            child: Opacity(
              opacity: (1 - (_verticalDragOffset / 400)).clamp(0.3, 1.0),
              child: PhotoViewGallery.builder(
                scrollPhysics: const BouncingScrollPhysics(),
                builder: (BuildContext context, int index) {
                  final item = widget.galleryItems[index];
                  final String previewUrl =
                      '$serverUrl/api/preview?path=${Uri.encodeComponent(item.path)}';
                  final String originalUrl =
                      '$serverUrl/api/download?path=${Uri.encodeComponent(item.path)}&inline=true';

                  return PhotoViewGalleryPageOptions.customChild(
                    child: _ProgressiveImage(
                      previewUrl: previewUrl,
                      originalUrl: originalUrl,
                    ),
                    initialScale: PhotoViewComputedScale.contained,
                    minScale: PhotoViewComputedScale.contained,
                    maxScale: PhotoViewComputedScale.covered * 8,
                    heroAttributes: PhotoViewHeroAttributes(tag: item.path),
                    controller: _getController(index),
                  );
                },
                itemCount: widget.galleryItems.length,
                backgroundDecoration:
                    const BoxDecoration(color: Colors.black),
                pageController: _pageController,
                onPageChanged: _onPageChanged,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Progressive image loader: shows preview first, then loads original in background.
class _ProgressiveImage extends StatefulWidget {
  final String previewUrl;
  final String originalUrl;

  const _ProgressiveImage({
    required this.previewUrl,
    required this.originalUrl,
  });

  @override
  State<_ProgressiveImage> createState() => _ProgressiveImageState();
}

class _ProgressiveImageState extends State<_ProgressiveImage> {
  File? _originalFile;
  bool _loadingOriginal = false;
  bool _showHdBadge = false;
  String? _error;

  @override
  void initState() {
    super.initState();
  }

  /// Called after preview is loaded; starts downloading the original.
  void _onPreviewLoaded() {
    if (_loadingOriginal || _originalFile != null) return;
    _loadingOriginal = true;
    _fetchOriginal();
  }

  Future<void> _fetchOriginal() async {
    try {
      final file = await OriginalCacheManager().getSingleFile(widget.originalUrl);
      if (mounted) {
        setState(() {
          _originalFile = file;
          _showHdBadge = true;
        });
        // Auto-hide the badge after 2 seconds
        Future.delayed(const Duration(seconds: 2), () {
          if (mounted) {
            setState(() {
              _showHdBadge = false;
            });
          }
        });
      }
    } catch (e) {
      // Original failed to load — just keep showing preview, no error to user
      debugPrint('Original image load failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        // Layer 1: always show preview as base
        CachedNetworkImage(
          imageUrl: widget.previewUrl,
          cacheManager: MTLSCacheManager(),
          fit: BoxFit.contain,
          placeholder: (context, url) => const Center(
            child: CircularProgressIndicator(color: Colors.white),
          ),
          imageBuilder: (context, imageProvider) {
            // Preview is ready — start loading original
            WidgetsBinding.instance.addPostFrameCallback((_) {
              _onPreviewLoaded();
            });
            return Image(image: imageProvider, fit: BoxFit.contain);
          },
          errorWidget: (context, url, error) => Center(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.broken_image, color: Colors.white, size: 50),
                const SizedBox(height: 8),
                Text(
                  'Failed to load image\n$error',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ],
            ),
          ),
        ),
        // Layer 2: original image overlaid on top when ready
        if (_originalFile != null)
          AnimatedOpacity(
            opacity: 1.0,
            duration: const Duration(milliseconds: 300),
            child: Image.file(
              _originalFile!,
              fit: BoxFit.contain,
              gaplessPlayback: true,
            ),
          ),
        // HD badge
        Positioned(
          bottom: 20,
          right: 20,
          child: AnimatedOpacity(
            opacity: _showHdBadge ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 500),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.6),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white24),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.hd_outlined, color: Colors.white, size: 18),
                  SizedBox(width: 4),
                  Text(
                    'Original',
                    style: TextStyle(color: Colors.white, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
