import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdfrx/pdfrx.dart';

import 'services/library_provider.dart';
import 'ui/alarm_watcher.dart';
import 'ui/workspace.dart';
import 'ui/lock_screen.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await pdfrxFlutterInitialize();
  runApp(const ProviderScope(child: StudyNotesApp()));
}

class StudyNotesApp extends ConsumerStatefulWidget {
  const StudyNotesApp({super.key});

  @override
  ConsumerState<StudyNotesApp> createState() => _StudyNotesAppState();
}

class _StudyNotesAppState extends ConsumerState<StudyNotesApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();
  // Decided once, when the library first loads, so turning the lock on in
  // settings does not immediately lock the current session.
  bool? _unlocked;

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(libraryProvider)?.settings;
    if (settings != null) {
      _unlocked ??= !(settings.lockEnabled && settings.lockPinHash.isNotEmpty);
    }
    final dark = settings?.darkMode ?? false;
    final preset = themeById(settings?.themeId);
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: 'StudyNotes',
      debugShowCheckedModeBanner: false,
      theme: buildStudyTheme(
        preset,
        dark: false,
        customTextColor: settings?.customTextColor,
        customBgColor: settings?.customBgColor,
      ),
      darkTheme: buildStudyTheme(
        preset,
        dark: true,
        customTextColor: settings?.customTextColor,
        customBgColor: settings?.customBgColor,
      ),
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      home: AlarmWatcher(
        navigatorKey: _navigatorKey,
        child: _unlocked == false
            ? LockScreen(onUnlocked: () => setState(() => _unlocked = true))
            : const WorkspaceScreen(),
      ),
    );
  }
}
