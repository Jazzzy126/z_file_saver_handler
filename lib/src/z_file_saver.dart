import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'package:flutter/services.dart';
import 'package:dio/dio.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:image_gallery_saver_plus/image_gallery_saver_plus.dart';
import 'package:z_permission_handler/z_permission_handler.dart';

import 'entity/z_image_type.dart';
import 'utils/z_image_type_utils.dart';

/// 文件保存工具类
/// 对外提供统一入口 [saveImageToGallery]，自动判断图片类型并保存
class ZFileSaver {
  /// 统一图片保存入口
  /// [context]：上下文（用于权限弹窗和结果提示）
  /// [imagePath]：图片路径（支持网络URL、Asset路径、本地文件路径、Base64字符串）
  static Future<void> saveImageToGallery(
    BuildContext context,
    String imagePath,
  ) async {
    try {
      // 1. 统一权限检查
      if (!await _checkAndRequestStoragePermission(context)) return;

      // 2. 统一获取App名称（用于文件名）
      final appName = await _getAppName();

      // 3. 根据图片类型处理字节数据
      final bytes = await _getImageBytesByType(imagePath);
      final ext = _inferImageExtension(imagePath);

      // 4. 统一保存字节数据到相册
      await _saveBytesToGallery(context, bytes, appName, ext);
    } catch (e) {
      _handleError(context, "图片保存失败", e);
    }
  }

  /// 根据图片类型，获取对应的字节数据
  static Future<Uint8List> _getImageBytesByType(String imagePath) async {
    switch (ZImageTypeUtil.getImageType(imagePath)) {
      case ZImageType.network:
        // 网络图片：下载字节
        final response = await Dio(
          BaseOptions(
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 15),
          ),
        ).get<List<int>>(
          imagePath,
          options: Options(responseType: ResponseType.bytes),
        );
        return Uint8List.fromList(response.data!);

      case ZImageType.asset:
        // Asset图片：加载资源字节
        final byteData = await rootBundle.load(imagePath);
        return byteData.buffer.asUint8List();

      case ZImageType.file:
        // 本地文件：读取文件字节
        final file = File(imagePath);
        if (!await file.exists()) {
          throw Exception("本地文件不存在：$imagePath");
        }
        return await file.readAsBytes();

      case ZImageType.base64:
        // Base64图片：解码字节
        final base64Data = imagePath.split(',').last;
        return base64Decode(base64Data);
    }
  }

  /// 通用字节数据保存方法
  static Future<void> _saveBytesToGallery(
    BuildContext context,
    Uint8List bytes,
    String appName,
    String ext,
  ) async {
    final fileName = _generateUnifiedFileName(appName, ext);
    final result = await ImageGallerySaverPlus.saveImage(
      bytes,
      quality: 90,
      name: fileName,
      isReturnImagePathOfIOS: true,
    );

    if (result is Map && result['isSuccess'] == true) {
      debugPrint('✅ 保存成功，路径：${result['filePath']}');
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text("已成功保存到相册")));
    } else {
      throw Exception("保存结果异常：$result");
    }
  }

  /// 获取App名称（用于文件名前缀）
  static Future<String> _getAppName() async {
    final packageInfo = await PackageInfo.fromPlatform();
    return packageInfo.appName;
  }

  /// 生成统一格式文件名：{App名称}_{yyyyMMdd}_{HHmmss}.{ext}
  static String _generateUnifiedFileName(String appName, String ext) {
    final now = DateTime.now();
    final base = "${appName}_"
        "${now.year}"
        "${now.month.toString().padLeft(2, '0')}"
        "${now.day.toString().padLeft(2, '0')}_"
        "${now.hour.toString().padLeft(2, '0')}"
        "${now.minute.toString().padLeft(2, '0')}"
        "${now.second.toString().padLeft(2, '0')}";
    return "$base.$ext";
  }

  /// 检查并请求存储权限
  static Future<bool> _checkAndRequestStoragePermission(
    BuildContext context,
  ) async {
    final permission = await _getStoragePermission();
    final granted = await ZPermission.checkAndRequestPermission(
      context,
      permissionItem: ZPermissionItem(
        title: '存储权限请求',
        desc: '需要访问您的相册或文件存储，以便保存图片。',
        permission: permission,
      ),
    );

    if (!granted) {
      debugPrint('❌ 用户未授予存储权限');
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text("请授予存储权限后重试")));
    }
    return granted;
  }

  /// 根据设备获取对应存储权限
  static Future<Permission> _getStoragePermission() async {
    if (Platform.isAndroid) {
      final deviceInfo = DeviceInfoPlugin();
      final androidInfo = await deviceInfo.androidInfo;
      return androidInfo.version.sdkInt > 32
          ? Permission.photos
          : Permission.storage;
    } else if (Platform.isIOS) {
      return Permission.photos;
    } else {
      return Permission.storage;
    }
  }

  /// 错误处理
  static void _handleError(
    BuildContext context,
    String message,
    dynamic error,
  ) {
    debugPrint('❌ $message: $error');
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text("$message，请重试")));
  }

  static String _inferImageExtension(String imagePath) {
    // Base64: data:image/png;base64,xxx
    if (imagePath.startsWith(RegExp(r'^data:image/'))) {
      final afterPrefix = imagePath.substring('data:image/'.length);
      final type = afterPrefix.split(';').first.toLowerCase();
      switch (type) {
        case 'jpeg':
          return 'jpg';
        case 'png':
        case 'jpg':
        case 'gif':
        case 'webp':
          return type;
        default:
          return 'jpg';
      }
    }

    // From path extension
    final dotIdx = imagePath.lastIndexOf('.');
    if (dotIdx != -1 && dotIdx < imagePath.length - 1) {
      final ext = imagePath.substring(dotIdx + 1).split('?').first.split('#').first.toLowerCase();
      switch (ext) {
        case 'jpeg':
          return 'jpg';
        case 'png':
        case 'jpg':
        case 'gif':
        case 'webp':
          return ext;
        default:
          break;
      }
    }
    return 'jpg';
  }
}
