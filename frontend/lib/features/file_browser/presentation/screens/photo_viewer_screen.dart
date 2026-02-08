import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:photo_view/photo_view.dart';
import 'package:photo_view/photo_view_gallery.dart';
import 'package:provider/provider.dart';

import '../../../../config/app_config.dart';
import '../../../../core/network/mtls_cache_manager.dart';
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
  final FocusNode _focusNode = FocusNode();
  bool _isZoomed = false;
  // 用于自定义下拉关闭手势
  double _verticalDragStart = 0;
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
      // 监听缩放状态变化，确保双击还原等操作也能更新 _isZoomed
      _scaleSubscriptions[index] = controller.outputStateStream.listen((state) {
        final zoomed = state.scale != null && state.scale! > 1.01;
        if (index == _currentIndex && zoomed != _isZoomed) {
          setState(() {
            _isZoomed = zoomed;
          });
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
    setState(() {
      final controller = _getController(_currentIndex);
      final currentScale = controller.scale ?? 1.0;
      final newScale = (currentScale * 1.2).clamp(0.1, 5.0);
      controller.scale = newScale;
    });
  }

  void _zoomOut() {
    setState(() {
      final controller = _getController(_currentIndex);
      final currentScale = controller.scale ?? 1.0;
      final newScale = (currentScale / 1.2).clamp(0.1, 5.0);
      controller.scale = newScale;
    });
  }

  void _resetZoom() {
    setState(() {
      final controller = _getController(_currentIndex);
      controller.scale = null; // Reset to initial scale
    });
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
              final controller = _getController(_currentIndex);
              final double zoomFactor = 0.1;
              final double newScale = (controller.scale ?? 1.0) -
                  (event.scrollDelta.dy > 0 ? zoomFactor : -zoomFactor);
              if (newScale >= 0.1 && newScale <= 5.0) {
                controller.scale = newScale;
              }
            }
          },
          child: GestureDetector(
            onVerticalDragStart: _isZoomed
                ? null
                : (details) {
                    _verticalDragStart = details.globalPosition.dy;
                    _verticalDragOffset = 0;
                  },
            onVerticalDragUpdate: _isZoomed
                ? null
                : (details) {
                    setState(() {
                      _verticalDragOffset =
                          details.globalPosition.dy - _verticalDragStart;
                      // 只允许下拉（正方向）
                      if (_verticalDragOffset < 0) _verticalDragOffset = 0;
                    });
                  },
            onVerticalDragEnd: _isZoomed
                ? null
                : (details) {
                    if (_verticalDragOffset > 100) {
                      Navigator.of(context).pop();
                    } else {
                      setState(() {
                        _verticalDragOffset = 0;
                      });
                    }
                  },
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
                    final String imageUrl =
                        '$serverUrl/api/preview?path=${Uri.encodeComponent(item.path)}';

                    return PhotoViewGalleryPageOptions(
                      imageProvider: CachedNetworkImageProvider(
                        imageUrl,
                        cacheManager: MTLSCacheManager(),
                      ),
                      initialScale: PhotoViewComputedScale.contained,
                      minScale: PhotoViewComputedScale.contained,
                      maxScale: PhotoViewComputedScale.covered * 2.5,
                      heroAttributes: PhotoViewHeroAttributes(tag: item.path),
                      controller: _getController(index),
                      errorBuilder: (context, error, stackTrace) => Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.broken_image,
                                color: Colors.white, size: 50),
                            const SizedBox(height: 8),
                            const Text(
                              'Failed to load image',
                              style: TextStyle(color: Colors.white70),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  itemCount: widget.galleryItems.length,
                  loadingBuilder: (context, event) => Center(
                    child: CircularProgressIndicator(
                      value: event == null
                          ? null
                          : event.cumulativeBytesLoaded /
                              (event.expectedTotalBytes ?? 1),
                      color: Colors.white,
                    ),
                  ),
                  backgroundDecoration:
                      const BoxDecoration(color: Colors.black),
                  pageController: _pageController,
                  onPageChanged: _onPageChanged,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
