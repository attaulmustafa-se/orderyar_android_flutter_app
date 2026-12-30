import 'package:flutter/material.dart';
import 'package:model_viewer_plus/model_viewer_plus.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../models/menu_item.dart';

/// Optional interactive 3D & AR viewer for dishes where the restaurant uploaded a `.glb`/`.gltf` model.
class ArDishViewerScreen extends StatelessWidget {
  const ArDishViewerScreen({super.key, required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final modelUrl = AppConfig.resolveMediaUrl(item.model3dUrl ?? '');
    return Scaffold(
      backgroundColor: AppTheme.espresso,
      appBar: AppBar(
        backgroundColor: AppTheme.espresso,
        foregroundColor: Colors.white,
        title: Text('${item.name} · 3D View', style: const TextStyle(color: Colors.white, fontSize: 17)),
      ),
      body: modelUrl.isEmpty
          ? const Center(
              child: Text(
                'No 3D model is configured for this dish.',
                style: TextStyle(color: Colors.white70),
              ),
            )
          : Stack(
              children: <Widget>[
                ModelViewer(
                  backgroundColor: AppTheme.espresso,
                  src: modelUrl,
                  alt: '3D view of ${item.name}',
                  ar: true,
                  autoRotate: true,
                  cameraControls: true,
                  disableZoom: false,
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 24,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.65),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.white12),
                    ),
                    child: const Row(
                      children: <Widget>[
                        Icon(Icons.view_in_ar_rounded, color: AppTheme.goldAccent, size: 20),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '360° interactive 3D view works on all phones. Drag to rotate or pinch to zoom. Tap the AR cube for table placement (requires an ARCore/ARKit device).',
                            style: TextStyle(color: Colors.white70, fontSize: 11.5),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
