import 'package:flutter/widgets.dart';

/// 「长按图片问小美」用的两种标记，只写进渲染树，不改排版、不参与手势。
///
/// 全局长按层（`ImageAskLayer`）找到手指下的图片后，沿渲染树往上看这两种标记：
/// - [ImageAskSource] 告诉它这张图的原图地址、名称和科目；
/// - [ImageAskOptOut] 告诉它这一片不参与长按问图。

/// 一张图（或包着图的一块区域）的来源信息。
///
/// [AppImage] 自己带了原图地址；页面知道名称或科目时，在卡片外面再包一层只填
/// [title] / [subject] 即可，离图片近的一层优先，缺的字段向外层取。
class ImageAskSource extends StatelessWidget {
  const ImageAskSource({
    required this.child,
    this.src = '',
    this.title = '',
    this.subject = '',
    super.key,
  });

  /// 原图地址，和 `AppImage.src` 同一套规则；留空表示由里层决定。
  final String src;

  /// 这张图的名称（作品名、范画名）。
  final String title;

  /// 科目名称：素描 / 色彩 / 速写。
  final String subject;

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MetaData(
      metaData: ImageAskSourceData(src: src, title: title, subject: subject),
      child: child,
    );
  }
}

/// [ImageAskSource] 写进渲染树的数据。
@immutable
class ImageAskSourceData {
  const ImageAskSourceData({
    required this.src,
    required this.title,
    required this.subject,
  });

  final String src;
  final String title;
  final String subject;
}

/// 这一片里的图片不参与长按问图。
///
/// 用在人脸与证件照、头像、登录页，以及长按另有用途或手指要停在图上操作的画布
/// （定点点评、取色、对比、裁剪、矫正）。
class ImageAskOptOut extends StatelessWidget {
  const ImageAskOptOut({required this.child, super.key});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return MetaData(metaData: const ImageAskOptOutData(), child: child);
  }
}

/// [ImageAskOptOut] 写进渲染树的数据。
@immutable
class ImageAskOptOutData {
  const ImageAskOptOutData();
}
