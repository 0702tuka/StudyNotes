import 'dart:io';

import 'package:flutter/services.dart';

/// Bridge to the iOS PencilKit availability check (platform channel
/// implemented in ios/Runner/AppDelegate.swift). On non-iOS platforms, or
/// if the channel is missing, this simply reports unavailable.
class PencilKit {
  static const _channel = MethodChannel('studynote/pencilkit');

  static bool get isIOSPlatform => Platform.isIOS;

  static Future<bool> isAvailable() async {
    if (!Platform.isIOS) return false;
    try {
      return await _channel.invokeMethod<bool>('isAvailable') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }
}
