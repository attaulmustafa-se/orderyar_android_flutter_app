import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';

/// Cached network food image resolver with smooth placeholder and broken-image fallback.
class DishImage extends StatelessWidget {
  const DishImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
  });

  final String url;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;

  @override
  Widget build(BuildContext context) {
    final resolved = AppConfig.resolveMediaUrl(url);
    final Widget image = resolved.isEmpty
        ? _fallback()
        : CachedNetworkImage(
            imageUrl: resolved,
            width: width,
            height: height,
            fit: fit,
            placeholder: (_, _) => Container(
              width: width,
              height: height,
              color: AppTheme.sandSoft,
              alignment: Alignment.center,
              child: const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.saffron),
              ),
            ),
            errorWidget: (_, _, _) => _fallback(),
          );
    if (borderRadius != null) {
      return ClipRRect(borderRadius: borderRadius!, child: image);
    }
    return image;
  }

  Widget _fallback() {
    return Container(
      width: width,
      height: height,
      color: AppTheme.sandSoft,
      alignment: Alignment.center,
      child: const Icon(Icons.restaurant_rounded, color: AppTheme.muted, size: 28),
    );
  }
}
