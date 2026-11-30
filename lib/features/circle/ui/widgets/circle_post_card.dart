import 'package:flutter/material.dart';

import '../../../../core/theme/app_font.dart';
import '../../../../core/ui/ui.dart';
import '../../../shell/ui/shell_layout.dart';
import '../../state/circle_state.dart';
import 'circle_action_buttons.dart';
import 'circle_badges.dart';
import 'circle_post_menu.dart';
import 'circle_video_play_button.dart';

/// 列表模式预览图左下角的格式图标。
const _kMediaChipImage = 'assets/images/circle/tp.png';
const _kMediaChipVideo = 'assets/images/circle/video.png';

/// 列表模式下的单个帖子卡片：作者 / 文字 / 配图 / 操作按钮。
///
/// 作者行右侧：只能删除时显示原版删除图标；能举报时显示「···」菜单。
class CirclePostCard extends StatelessWidget {
  const CirclePostCard({
    super.key,
    required this.post,
    required this.onLike,
    required this.onComment,
    required this.onFavorite,
    required this.onTap,
    this.onDeletePost,
    this.onReportPost,
  });

  final CirclePost post;
  final VoidCallback onLike;
  final VoidCallback onComment;
  final VoidCallback onFavorite;
  final VoidCallback onTap;
  final VoidCallback? onDeletePost;
  final VoidCallback? onReportPost;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    return AppPressable(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(ui(16)),
        ),
        padding: EdgeInsets.fromLTRB(ui(12), ui(12), ui(12), ui(8)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            _CardAuthor(
              post: post,
              onDeletePost: onDeletePost,
              onReportPost: onReportPost,
            ),
            SizedBox(height: ui(8)),
            Text(
              post.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: const Color(0xFF000000),
                fontSize: ui(14),
                fontFamily: 'PingFang SC',
                height: 19.6 / 14,
              ),
            ),
            SizedBox(height: ui(6)),
            Text(
              post.timeLabel,
              style: TextStyle(
                color: const Color(0xFFB6B5BB),
                fontSize: ui(13),
                fontFamily: 'PingFang SC',
              ),
            ),
            SizedBox(height: ui(13)),
            _CardImage(post: post),
            SizedBox(height: ui(12)),
            CircleActionRow(
              post: post,
              onLike: onLike,
              onComment: onComment,
              onFavorite: onFavorite,
            ),
            SizedBox(height: ui(4)),
          ],
        ),
      ),
    );
  }
}

class _CardAuthor extends StatelessWidget {
  const _CardAuthor({required this.post, this.onDeletePost, this.onReportPost});

  final CirclePost post;
  final VoidCallback? onDeletePost;
  final VoidCallback? onReportPost;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    final hasMenu = onDeletePost != null || onReportPost != null;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        AppAvatar(
          name: post.author.name,
          url: post.author.avatarUrl,
          size: ui(40),
        ),
        SizedBox(width: ui(11)),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      post.author.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: const Color(0xFF0B081A),
                        fontSize: ui(16),
                        fontFamily: 'PingFang SC',
                        fontWeight: AppFont.w600,
                      ),
                    ),
                  ),
                  if (post.badges.isNotEmpty) ...[
                    SizedBox(width: ui(12)),
                    CircleBadgeRow(badges: post.badges),
                  ],
                ],
              ),
              Transform.translate(
                offset: Offset(0, -ui(2)),
                child: Text(
                  formatCircleAuthorRole(post.author.role),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: const Color(0xFFB6B5BB),
                    fontSize: ui(13),
                    fontFamily: 'PingFang SC',
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasMenu)
          Transform.translate(
            offset: Offset(0, -ui(4)),
            child: CirclePostMenuButton(
              onDelete: onDeletePost,
              onReport: onReportPost,
            ),
          ),
      ],
    );
  }
}

class _CardImage extends StatefulWidget {
  const _CardImage({required this.post});

  final CirclePost post;

  @override
  State<_CardImage> createState() => _CardImageState();
}

class _CardImageState extends State<_CardImage> {
  ImageStream? _imageStream;
  ImageStreamListener? _imageStreamListener;
  double? _detectedAspectRatio;

  CirclePost get post => widget.post;

  @override
  void initState() {
    super.initState();
    _resolveMediaAspectRatio();
  }

  @override
  void didUpdateWidget(covariant _CardImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.post.id != widget.post.id ||
        oldWidget.post.imageUrl != widget.post.imageUrl ||
        oldWidget.post.mediaKind != widget.post.mediaKind) {
      _detectedAspectRatio = null;
      _resolveMediaAspectRatio();
    }
  }

  @override
  void dispose() {
    _clearImageStreamListener();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;

    return ClipRRect(
      borderRadius: BorderRadius.circular(ui(12)),
      child: AspectRatio(
        aspectRatio: _effectiveAspectRatio,
        child: switch (post.mediaKind) {
          PostMediaKind.image => _ImageCover(url: post.imageUrl),
          PostMediaKind.video => _VideoCover(post: post),
          PostMediaKind.audio => _AudioCover(post: post),
        },
      ),
    );
  }

  double get _effectiveAspectRatio =>
      _detectedAspectRatio ?? _safeAspectRatio(post.imageAspectRatio);

  double _safeAspectRatio(double value) {
    if (value <= 0 || value.isNaN || value.isInfinite) return 3 / 4;
    return value.clamp(0.35, 2.4);
  }

  void _resolveMediaAspectRatio() {
    _clearImageStreamListener();
    final url = post.imageUrl;
    if (url.isEmpty) return;

    // 只为读宽高比：长边 512 足够精确（误差不到 0.2%），不必整张原图解码。
    final provider = ResizeImage(
      NetworkImage(url),
      width: 512,
      height: 512,
      policy: ResizeImagePolicy.fit,
    );
    final stream = provider.resolve(const ImageConfiguration());
    late final ImageStreamListener listener;
    listener = ImageStreamListener((info, _) {
      final width = info.image.width;
      final height = info.image.height;
      if (height <= 0 || width <= 0 || !mounted) return;
      final aspect = _safeAspectRatio(width / height);
      if ((_detectedAspectRatio ?? 0) == aspect) return;
      setState(() => _detectedAspectRatio = aspect);
    }, onError: (_, _) {});
    _imageStream = stream;
    _imageStreamListener = listener;
    stream.addListener(listener);
  }

  void _clearImageStreamListener() {
    final stream = _imageStream;
    final listener = _imageStreamListener;
    if (stream != null && listener != null) {
      stream.removeListener(listener);
    }
    _imageStream = null;
    _imageStreamListener = null;
  }
}

/// 铺满封面框的网络图（cover），只解码到框 × dpr 那么大。
class _BoxDecodedNetworkImage extends StatelessWidget {
  const _BoxDecodedNetworkImage({
    required this.url,
    required this.errorBuilder,
    this.loadingBuilder,
  });

  final String url;
  final ImageErrorWidgetBuilder errorBuilder;
  final ImageLoadingBuilder? loadingBuilder;

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.maybeDevicePixelRatioOf(context) ?? 1;
    return DecodeSizeBuilder(
      builder: (context, constraints) => Image(
        image: BoxDecodeImage.wrap(
          NetworkImage(url),
          box: constraints.biggest,
          devicePixelRatio: dpr,
        ),
        fit: BoxFit.cover,
        errorBuilder: errorBuilder,
        loadingBuilder: loadingBuilder,
      ),
    );
  }
}

/// 图片帖封面：直接铺整张图，加载中 / 加载失败做兜底。
class _ImageCover extends StatelessWidget {
  const _ImageCover({required this.url});

  final String url;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (url.isEmpty)
          Container(
            color: const Color(0xFFEFEFF4),
            alignment: Alignment.center,
            child: Icon(
              Icons.image_not_supported_outlined,
              size: ui(32),
              color: const Color(0xFFB6B5BB),
            ),
          )
        else
          _BoxDecodedNetworkImage(
            url: url,
            errorBuilder: (context, error, stack) =>
                Container(color: const Color(0xFFD9D9D9)),
            loadingBuilder: (context, child, loadingProgress) {
              if (loadingProgress == null) return child;
              return Container(
                color: const Color(0xFFEFEFF4),
                alignment: Alignment.center,
                child: const AppLoadingIndicator(),
              );
            },
          ),
        Positioned(
          left: ui(8),
          bottom: ui(8),
          child: const _MediaTypeChip(
            iconAsset: _kMediaChipImage,
            label: '图片',
          ),
        ),
      ],
    );
  }
}

/// 视频帖封面：海报（coverImg 或退化深色背景）+ 中央播放按钮 + 左下「视频」标记。
class _VideoCover extends StatelessWidget {
  const _VideoCover({required this.post});

  final CirclePost post;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (post.imageUrl.isNotEmpty)
          _BoxDecodedNetworkImage(
            url: post.imageUrl,
            errorBuilder: (_, _, _) =>
                const ColoredBox(color: Color(0xFF1B1530)),
          )
        else
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF252035), Color(0xFF0B081A)],
              ),
            ),
          ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x66000000)],
            ),
          ),
        ),
        const Center(child: CircleVideoPlayButton()),
        Positioned(
          left: ui(8),
          bottom: ui(8),
          child: const _MediaTypeChip(
            iconAsset: _kMediaChipVideo,
            label: '视频',
          ),
        ),
      ],
    );
  }
}

/// 历史音频帖封面：封面图（没有时用浅紫渐变 + 耳机图标）+ 中央播放按钮 + 左下「音频」标记。
class _AudioCover extends StatelessWidget {
  const _AudioCover({required this.post});

  final CirclePost post;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (post.imageUrl.isNotEmpty)
          _BoxDecodedNetworkImage(
            url: post.imageUrl,
            errorBuilder: (_, _, _) => const _AudioGradient(),
          )
        else
          const _AudioGradient(),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x00000000), Color(0x55000000)],
            ),
          ),
        ),
        Center(
          child: Container(
            width: ui(48),
            height: ui(48),
            decoration: const BoxDecoration(
              color: AppColors.brand,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.play_arrow_rounded,
              color: Colors.white,
              size: ui(28),
            ),
          ),
        ),
        Positioned(
          left: ui(8),
          bottom: ui(8),
          child: const _MediaTypeChip(
            icon: Icons.headphones_outlined,
            label: '音频',
          ),
        ),
      ],
    );
  }
}

class _AudioGradient extends StatelessWidget {
  const _AudioGradient();

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.brandTint, AppColors.brand],
        ),
      ),
      child: Center(
        child: Icon(
          Icons.headphones_outlined,
          color: Colors.white.withValues(alpha: 0.85),
          size: ui(56),
        ),
      ),
    );
  }
}

/// 格式标记：图片、视频用原版位图，音频没有可用位图，用线性图标。
class _MediaTypeChip extends StatelessWidget {
  const _MediaTypeChip({required this.label, this.iconAsset, this.icon});

  final String label;
  final String? iconAsset;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final ui = DashboardScaleScope.of(context).ui;
    final asset = iconAsset;
    return Container(
      padding: EdgeInsets.symmetric(horizontal: ui(8), vertical: ui(3)),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(ui(7)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (asset != null)
            Image.asset(
              asset,
              width: ui(12),
              height: ui(12),
              fit: BoxFit.contain,
              excludeFromSemantics: true,
            )
          else
            Icon(icon, size: ui(12), color: Colors.white),
          SizedBox(width: ui(4)),
          Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontSize: ui(11),
              fontFamily: 'PingFang SC',
              height: 1,
            ),
          ),
        ],
      ),
    );
  }
}
