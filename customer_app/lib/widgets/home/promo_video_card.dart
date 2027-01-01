import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';
import '../../services/extra_services.dart';

/// Inline muted looping homepage video card managed by Admin Web (1 active video at a time).
class PromoVideoCard extends StatefulWidget {
  const PromoVideoCard({super.key, required this.video});

  final PromoVideoModel video;

  @override
  State<PromoVideoCard> createState() => _PromoVideoCardState();
}

class _PromoVideoCardState extends State<PromoVideoCard> {
  VideoPlayerController? _ctrl;
  bool _ready = false;
  bool _muted = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _initController();
  }

  @override
  void didUpdateWidget(covariant PromoVideoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.video.videoUrl != widget.video.videoUrl) {
      _disposeController();
      _initController();
    }
  }

  Future<void> _initController() async {
    final resolved = AppConfig.resolveMediaUrl(widget.video.videoUrl);
    final uri = Uri.tryParse(resolved);
    if (uri == null) {
      setState(() => _failed = true);
      return;
    }
    try {
      final ctrl = VideoPlayerController.networkUrl(uri);
      _ctrl = ctrl;
      await ctrl.initialize();
      await ctrl.setLooping(true);
      await ctrl.setVolume(0);
      await ctrl.play();
      if (mounted) {
        setState(() {
          _ready = true;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _disposeController() {
    _ctrl?.dispose();
    _ctrl = null;
    _ready = false;
  }

  @override
  void dispose() {
    _disposeController();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final ctrl = _ctrl;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? AppTheme.darkSurface : Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: isDark ? AppTheme.darkBorder : AppTheme.sandBorder),
        boxShadow: AppTheme.softShadow(isDark),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          AspectRatio(
            aspectRatio: _ready && ctrl != null ? ctrl.value.aspectRatio.clamp(1.2, 2.0) : 16 / 9,
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                Container(
                  color: AppTheme.espresso,
                  child: _ready && ctrl != null
                      ? GestureDetector(
                          onTap: () {
                            if (ctrl.value.isPlaying) {
                              ctrl.pause();
                            } else {
                              ctrl.play();
                            }
                            setState(() {});
                          },
                          child: VideoPlayer(ctrl),
                        )
                      : const Center(
                          child: Icon(Icons.play_circle_outline_rounded, color: AppTheme.amberWarm, size: 46),
                        ),
                ),
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.60),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(Icons.local_fire_department_rounded, color: AppTheme.amberWarm, size: 13),
                        SizedBox(width: 4),
                        Text(
                          'FEATURED VIDEO',
                          style: TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w800, letterSpacing: 0.6),
                        ),
                      ],
                    ),
                  ),
                ),
                if (_ready && ctrl != null)
                  Positioned(
                    bottom: 10,
                    right: 10,
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.62),
                      shape: const CircleBorder(),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: () async {
                          final nextMuted = !_muted;
                          await ctrl.setVolume(nextMuted ? 0 : 1);
                          if (mounted) setState(() => _muted = nextMuted);
                        },
                        child: Padding(
                          padding: const EdgeInsets.all(8),
                          child: Icon(
                            _muted ? Icons.volume_off_rounded : Icons.volume_up_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.video.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: isDark ? AppTheme.darkText : AppTheme.espresso,
                        ),
                      ),
                      if (widget.video.caption != null && widget.video.caption!.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 2),
                        Text(
                          widget.video.caption!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? AppTheme.darkMuted : AppTheme.muted,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (widget.video.targetMenuItemId != null && widget.video.targetMenuItemId!.isNotEmpty) ...<Widget>[
                  const SizedBox(width: 10),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                      minimumSize: Size.zero,
                    ),
                    onPressed: () => context.push('/menu/${widget.video.targetMenuItemId}'),
                    child: const Text('Order Now', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
