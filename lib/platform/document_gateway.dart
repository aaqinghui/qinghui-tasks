// Shared system document picker. The platform owns the destination URI.
// Restrict the suggested type to formats emitted by the local codecs;
// no callbacks carry database or remote service credentials.
import 'dart:convert';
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
      if (utf8.encode(content).length > 25 * 1024 * 1024) {
        throw const DocumentGatewayException('文件超过 25 MiB，请缩小范围');
      }
      return await _channel.invokeMethod<String>('exportText', {
        'suggestedName': suggestedName,
        'content': content,
        'mimeType': suggestedName.endsWith('.ics')
            ? 'text/calendar'
            : suggestedName.endsWith('.csv')
            ? 'text/csv'
            : 'application/json',
      });
    } on MissingPluginException {
      throw const DocumentGatewayException('当前平台尚未接入文件选择器');
    } on PlatformException catch (error) {
      throw DocumentGatewayException(error.message ?? '无法导出文件');
    }
  }

  Future<String?> pickText() async {
    try {
      return await _channel.invokeMethod<String>('pickText');
    } on MissingPluginException {
      throw const DocumentGatewayException('当前平台尚未接入文件选择器');
    } on PlatformException catch (error) {
      throw DocumentGatewayException(error.message ?? '无法读取文件');
    }
  }
}

class DocumentGatewayException implements Exception {
  const DocumentGatewayException(this.message);

  final String message;

  @override
  String toString() => message;
}
