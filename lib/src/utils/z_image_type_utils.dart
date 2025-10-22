import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../entity/z_image_type.dart';

/// 图片类型处理工具类
/// 统一处理图片类型判断和ImageProvider创建
class ZImageTypeUtil {
  /// 根据URL/路径判断图片类型
  static ZImageType getImageType(String path) {
    // 检测Base64图片（格式：data:image/xxx;base64,xxxx）
    if (path.startsWith(RegExp(r'^data:image/'))) {
      return ZImageType.base64;
    }
    // 检测网络图片（http/https开头）
    else if (path.startsWith(RegExp(r'^http[s]?://'))) {
      return ZImageType.network;
    }
    // 检测Asset资源（assets/开头）
    else if (path.startsWith('assets/')) {
      return ZImageType.asset;
    }
    // 默认为本地文件
    else {
      return ZImageType.file;
    }
  }

  /// 根据路径创建对应的ImageProvider
  static ImageProvider getImageProvider(String path) {
    switch (getImageType(path)) {
      case ZImageType.network:
        return NetworkImage(path);
      case ZImageType.asset:
        return AssetImage(path);
      case ZImageType.file:
        return FileImage(File(path));
      case ZImageType.base64:
        // 解析Base64字符串（去除前缀）
        final base64Data = path.split(',').last;
        final bytes = base64Decode(base64Data);
        return MemoryImage(bytes);
    }
  }
}
