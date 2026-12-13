import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/biometric.dart';
import '../services/library_provider.dart';
import '../services/pin_lock.dart';

/// Full-screen PIN entry shown at launch when the app lock is on.
/// The library contents are not built until the correct PIN is entered.
class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key, required this.onUnlocked});
  final VoidCallback onUnlocked;

  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _controller = TextEditingController();
  String? _error;
  bool _biometricTried = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _tryBiometric());
  }

  bool get _biometricEnabled =>
      ref.read(libraryProvider)?.settings.biometricUnlockEnabled ?? false;

  /// Try biometrics once at launch (when enabled); PIN stays available.
  Future<void> _tryBiometric() async {
    if (_biometricTried || !_biometricEnabled) return;
    _biometricTried = true;
    if (await BiometricUnlock.authenticate() && mounted) {
      widget.onUnlocked();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final hash = ref.read(libraryProvider)?.settings.lockPinHash ?? '';
    if (verifyPin(_controller.text, hash)) {
      widget.onUnlocked();
    } else {
      setState(() {
        _error = 'PINが違います';
        _controller.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline, size: 56),
              const SizedBox(height: 16),
              const Text(
                'StudyNotesはロックされています',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: _controller,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                textAlign: TextAlign.center,
                decoration: InputDecoration(
                  labelText: 'PIN',
                  errorText: _error,
                  border: const OutlineInputBorder(),
                ),
                onSubmitted: (_) => _submit(),
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _submit, child: const Text('解除する')),
              if (_biometricEnabled && BiometricUnlock.isSupportedPlatform) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    _biometricTried = false;
                    await _tryBiometric();
                  },
                  icon: const Icon(Icons.fingerprint),
                  label: const Text('生体認証で解除'),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Ask for a new PIN (4+ digits, entered twice). Returns the PIN or null.
Future<String?> showSetPinDialog(BuildContext context) async {
  final first = TextEditingController();
  final second = TextEditingController();
  String? error;
  final pin = await showDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('PINを設定'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: first,
              autofocus: true,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'PIN（4桁以上）'),
            ),
            TextField(
              controller: second,
              obscureText: true,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: InputDecoration(
                labelText: 'もう一度入力',
                errorText: error,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () {
              if (first.text.length < 4) {
                setLocal(() => error = '4桁以上で入力してください');
              } else if (first.text != second.text) {
                setLocal(() => error = '2回の入力が一致しません');
              } else {
                Navigator.pop(ctx, first.text);
              }
            },
            child: const Text('設定する'),
          ),
        ],
      ),
    ),
  );
  first.dispose();
  second.dispose();
  return pin;
}

/// Ensure a PIN exists, prompting to set one if needed. Returns true when a
/// PIN is set afterwards.
Future<bool> ensurePinSet(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(libraryProvider)?.settings;
  if (settings == null) return false;
  if (settings.lockPinHash.isNotEmpty) return true;
  final pin = await showSetPinDialog(context);
  if (pin == null) return false;
  ref.read(libraryProvider.notifier).mutate((_) {
    settings.lockPinHash = hashPin(pin);
  });
  return true;
}

/// Verify the PIN in a dialog. Prompts to set one first when unset.
/// Returns true only when the correct PIN was entered (or just set).
Future<bool> verifyPinDialog(
  BuildContext context,
  WidgetRef ref, {
  String title = 'PINを入力',
}) async {
  final settings = ref.read(libraryProvider)?.settings;
  if (settings == null) return false;
  if (settings.lockPinHash.isEmpty) {
    return ensurePinSet(context, ref);
  }
  final controller = TextEditingController();
  String? error;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          obscureText: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(labelText: 'PIN', errorText: error),
          onSubmitted: (_) {
            if (verifyPin(controller.text, settings.lockPinHash)) {
              Navigator.pop(ctx, true);
            } else {
              setLocal(() => error = 'PINが違います');
              controller.clear();
            }
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () {
              if (verifyPin(controller.text, settings.lockPinHash)) {
                Navigator.pop(ctx, true);
              } else {
                setLocal(() => error = 'PINが違います');
                controller.clear();
              }
            },
            child: const Text('解除する'),
          ),
        ],
      ),
    ),
  );
  controller.dispose();
  return ok ?? false;
}
