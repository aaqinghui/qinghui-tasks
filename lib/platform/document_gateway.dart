import 'package:flutter/services.dart';

class DocumentGateway {
  const DocumentGateway({
    MethodChannel channel = const MethodChannel('qinghui/documents'),
  }) : _channel = channel;

  final MethodChannel _channel;

  Future<String?> exportText({
    required String suggestedName,
    required String content,
  }) async {
    try {
      return await _channel.invokeMethod<String>('exportText', {
        'suggestedName': suggestedName,
        'content': content,
        'mimeType': 'application/json',
      });
    } on MissingPluginException {
      throw const DocumentGatewayException('当前平台尚未接入文件选择器');
    } on PlatformException catch (error) {
      throw DocumentGatewayException(error.message ?? '无法导出备份');
    }
  }

  Future<String?> pickText() async {
    try {
      return await _channel.invokeMethod<String>('pickText');
    } on MissingPluginException {
      throw const DocumentGatewayException('当前平台尚未接入文件选择器');
    } on PlatformException catch (error) {
      throw DocumentGatewayException(error.message ?? '无法读取备份');
    }
  }
}

class DocumentGatewayException implements Exception {
  const DocumentGatewayException(this.message);

  final String message;

  @override
  String toString() => message;
}
