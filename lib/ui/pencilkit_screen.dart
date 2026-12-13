import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../services/pencilkit.dart';

/// Dedicated PencilKit canvas (iPad/iPhone only).
///
/// Kept as a separate screen so the existing editor and its ink engine are
/// untouched. The native side (ios/Runner/AppDelegate.swift) provides a
/// PKCanvasView with the system tool picker; stroke changes are reported
/// over a per-view method channel and shown as a stroke count. Saving the
/// drawing into a note is not wired up yet.
class PencilKitScreen extends StatefulWidget {
  const PencilKitScreen({super.key});

  @override
  State<PencilKitScreen> createState() => _PencilKitScreenState();
}

class _PencilKitScreenState extends State<PencilKitScreen> {
  int _strokeCount = 0;
  MethodChannel? _channel;

  void _onPlatformViewCreated(int id) {
    _channel = MethodChannel('studynote/pencilkit_view_$id');
    _channel!.setMethodCallHandler((call) async {
      if (call.method == 'drawingChanged' && mounted) {
        setState(() => _strokeCount = (call.arguments as num?)?.toInt() ?? 0);
      }
      return null;
    });
  }

  Future<void> _clear() async {
    try {
      await _channel?.invokeMethod<void>('clear');
    } on MissingPluginException {
      // Native side unavailable; nothing to clear.
    } on PlatformException {
      // Ignore: the canvas simply stays as-is.
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!PencilKit.isIOSPlatform) {
      return Scaffold(
        appBar: AppBar(title: const Text('PencilKitキャンバス')),
        body: const Center(child: Text('PencilKitはiPad / iPhoneでのみ使えます')),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text('PencilKitキャンバス'),
        actions: [
          Center(child: Text('$_strokeCount ストローク')),
          IconButton(
            tooltip: '全消し',
            icon: const Icon(Icons.delete_sweep_outlined),
            onPressed: _clear,
          ),
        ],
      ),
      body: UiKitView(
        viewType: 'studynote/pencilkit_view',
        onPlatformViewCreated: _onPlatformViewCreated,
      ),
    );
  }
}
