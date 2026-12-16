import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/user_model.dart';
import '../../providers/auth_provider.dart';
import '../../utils/helpers.dart';
import '../../utils/validators.dart';
import '../../widgets/common/dialogs.dart';
import '../settings/settings_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  @override
  void initState() {
    super.initState();
    // Atualiza em silêncio (ex.: o email pode ter sido verificado entretanto)
    context.read<AuthProvider>().reloadUser().catchError((_) {});
  }

  Future<void> _editName(AppUser user) async {
    final newName = await showDialog<String>(
      context: context,
      builder: (_) => _EditNameDialog(initialName: user.displayName ?? ''),
    );
    if (newName == null || newName == user.displayName || !mounted) return;

    try {
      await context.read<AuthProvider>().updateDisplayName(newName);
      if (!mounted) return;
      showSnack(context, 'Name updated');
    } catch (e) {
      if (!mounted) return;
      showSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _resendVerification() async {
    try {
      await context.read<AuthProvider>().resendVerificationEmail();
      if (!mounted) return;
      showSnack(context, 'Verification email sent. Check your inbox.');
    } catch (e) {
      if (!mounted) return;
      showSnack(context, e.toString(), isError: true);
    }
  }

  Future<void> _signOut() async {
    final confirmed = await showConfirmDialog(
      context,
      title: 'Sign out?',
      message: 'You will need to sign in again to see your library.',
      confirmLabel: 'Sign out',
    );
    if (!confirmed || !mounted) return;

    final auth = context.read<AuthProvider>();
    // Fecha o perfil primeiro; depois o AuthGate mostra o login
    Navigator.of(context).popUntil((route) => route.isFirst);
    await auth.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final auth = context.watch<AuthProvider>();
    final user = auth.appUser;

    // Entre o sign out e o fecho do ecrã pode não haver utilizador
    if (user == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Avatar, nome e email
          Center(
            child: CircleAvatar(
              radius: 44,
              backgroundImage:
              user.photoUrl != null ? NetworkImage(user.photoUrl!) : null,
              child: user.photoUrl == null
                  ? Text(user.initials, style: theme.textTheme.headlineSmall)
                  : null,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            user.nameOrEmail,
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineSmall,
          ),
          if (user.email != null)
            Text(
              user.email!,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          const SizedBox(height: 24),

          // Informação da conta
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: Icon(
                    user.isGoogle ? Icons.g_mobiledata : Icons.email_outlined,
                    size: user.isGoogle ? 32 : 24,
                  ),
                  title: const Text('Sign-in method'),
                  subtitle: Text(user.providerLabel),
                ),
                // O Google já garante o email; só faz sentido para email/password
                if (!user.isGoogle)
                  ListTile(
                    leading: Icon(
                      user.emailVerified
                          ? Icons.verified_outlined
                          : Icons.mark_email_unread_outlined,
                      color: user.emailVerified ? Colors.green : Colors.orange,
                    ),
                    title: const Text('Email'),
                    subtitle: Text(
                      user.emailVerified ? 'Verified' : 'Not verified yet',
                    ),
                    trailing: user.emailVerified
                        ? null
                        : TextButton(
                      onPressed:
                      auth.isLoading ? null : _resendVerification,
                      child: const Text('Resend'),
                    ),
                  ),
                ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Member since'),
                  subtitle: Text(formatDate(user.createdAt)),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),

          // Ações
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Edit name'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: auth.isLoading ? null : () => _editName(user),
                ),
                ListTile(
                  leading: const Icon(Icons.settings_outlined),
                  title: const Text('Settings'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const SettingsScreen()),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          OutlinedButton.icon(
            onPressed: _signOut,
            icon: Icon(Icons.logout, color: theme.colorScheme.error),
            label: Text(
              'Sign out',
              style: TextStyle(color: theme.colorScheme.error),
            ),
          ),
        ],
      ),
    );
  }
}

/// Diálogo para mudar o nome. É um StatefulWidget para o controller
/// ser libertado (dispose) só quando o diálogo fecha de vez.
class _EditNameDialog extends StatefulWidget {
  const _EditNameDialog({required this.initialName});

  final String initialName;

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller =
  TextEditingController(text: widget.initialName);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.pop(context, _controller.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit name'),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
          textCapitalization: TextCapitalization.words,
          onFieldSubmitted: (_) => _save(),
          validator: Validators.name,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}