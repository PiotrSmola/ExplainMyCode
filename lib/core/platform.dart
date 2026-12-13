import 'package:flutter/services.dart';

/// Small bridge to Android features implemented in MainActivity.
class PlatformBridge {
  const PlatformBridge();

  static const _channel = MethodChannel('explain_my_code/platform');

  /// Opens a github.com page in the browser. Other hosts are refused on both
  /// sides of the channel.
  Future<bool> openGitHub(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.scheme != 'https' || uri.host != 'github.com') {
      return false;
    }
    try {
      return await _channel.invokeMethod<bool>('openUrl', {'url': url}) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }
}
