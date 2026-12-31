import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/session.dart';
import '../core/theme.dart';
import '../widgets/common.dart';
import '../widgets/cards.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  String? _error = session.notice;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (!_form.currentState!.validate()) return;
    setState(() => _error = null);
    try {
      await session.login(_username.text.trim(), _password.text);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 400),
              child: PlainCard(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(28, 32, 28, 20),
                  child: Form(key: _form, child: _fields()),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _fields() {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Align(
            alignment: Alignment.centerLeft,
            child:
                IconBadge(Icons.storefront, color: AppColors.royal, size: 52),
          ),
          const SizedBox(height: 18),
          const Text('Stall Management',
              style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
          const Text('Log in to see bazaars and book stalls.',
              style: TextStyle(color: AppColors.muted, fontSize: 16)),
          const SizedBox(height: 20),
          if (_error != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.errorSoft,
                borderRadius: BorderRadius.circular(10),
              ),
              child:
                  Text(_error!, style: const TextStyle(color: AppColors.error)),
            ),
            const SizedBox(height: 16),
          ],
          Field(
            label: 'Username',
            controller: _username,
            autofill: const [AutofillHints.username],
            validator: (v) =>
                v.trim().length < 4 ? 'Enter your username' : null,
          ),
          Field(
            label: 'Password',
            controller: _password,
            obscure: _hidden,
            autofill: const [AutofillHints.password],
            validator: (v) =>
                v.length < 8 ? 'The password has at least 8 characters' : null,
            onSubmitted: _login,
            suffix: IconButton(
              tooltip: _hidden ? 'Show password' : 'Hide password',
              onPressed: () => setState(() => _hidden = !_hidden),
              icon: Icon(_hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
            ),
          ),
          BusyButton(label: 'Log in', onPressed: _login),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => openPage<void>(context, const RegisterScreen()),
            child: const Text('New staff member? Request an account'),
          ),
          TextButton(
            onPressed: () => showServerDialog(context),
            child: const Text('Server address',
                style: TextStyle(color: AppColors.muted)),
          ),
        ],
      ),
    );
  }
}

/// Lets a phone point to the computer that runs the backend.
Future<void> showServerDialog(BuildContext context) async {
  final url = await showDialog<String>(
    context: context,
    builder: (_) => const _ServerDialog(),
  );
  if (url == null) return;
  await session.setServer(url);
  if (context.mounted) showMessage(context, 'Server address saved');
}

class _ServerDialog extends StatefulWidget {
  const _ServerDialog();

  @override
  State<_ServerDialog> createState() => _ServerDialogState();
}

class _ServerDialogState extends State<_ServerDialog> {
  final _controller = TextEditingController(text: api.baseUrl);
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    var url = _controller.text.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.scheme.startsWith('http') || uri.host.isEmpty) {
      setState(() => _error = 'Start with http:// or https://');
      return;
    }
    Navigator.pop(context, url);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Server address'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        const Text(
            'On a real phone, use the address of the computer that runs the backend, for example http://192.168.1.5:8003.'),
        const SizedBox(height: 16),
        TextField(
          controller: _controller,
          keyboardType: TextInputType.url,
          decoration: InputDecoration(labelText: 'Address', errorText: _error),
        ),
      ]),
      actions: [
        TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel')),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
