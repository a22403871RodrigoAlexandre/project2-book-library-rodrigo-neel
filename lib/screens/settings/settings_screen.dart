import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/settings_provider.dart';
import '../../widgets/common/dialogs.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  Future<void> _changeTheme(BuildContext context, ThemeMode mode) async {
    try {
      await context.read<SettingsProvider>().setThemeMode(mode);
    } catch (e) {
      if (!context.mounted) return;
      showSnack(context, e.toString(), isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final themeMode = context.watch<SettingsProvider>().themeMode;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Appearance', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          SegmentedButton<ThemeMode>(
            segments: const [
              ButtonSegment(
                value: ThemeMode.system,
                icon: Icon(Icons.brightness_auto_outlined),
                label: Text('System'),
              ),
              ButtonSegment(
                value: ThemeMode.light,
                icon: Icon(Icons.light_mode_outlined),
                label: Text('Light'),
              ),
              ButtonSegment(
                value: ThemeMode.dark,
                icon: Icon(Icons.dark_mode_outlined),
                label: Text('Dark'),
              ),
            ],
            selected: {themeMode},
            onSelectionChanged: (selection) =>
                _changeTheme(context, selection.first),
          ),
          const SizedBox(height: 8),
          Text(
            'Saved to your account, so it follows you to other devices.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 32),
          Text('About', style: theme.textTheme.titleSmall),
          const Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(Icons.auto_stories_outlined),
                  title: Text('Book Tracker'),
                  subtitle: Text('Version 2.0.0'),
                ),
                ListTile(
                  leading: Icon(Icons.public),
                  title: Text('Book data'),
                  subtitle: Text('Open Library API (openlibrary.org)'),
                ),
                ListTile(
                  leading: Icon(Icons.code),
                  title: Text('Built with'),
                  subtitle: Text('Flutter and Firebase'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}