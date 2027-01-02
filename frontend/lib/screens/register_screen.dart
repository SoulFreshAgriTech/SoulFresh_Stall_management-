import 'package:flutter/material.dart';

import '../core/api.dart';
import '../core/theme.dart';
import '../widgets/cards.dart';
import '../widgets/common.dart';
import '../widgets/market_scene.dart';
import '../widgets/modern.dart';

/// A sub-admin asks for an account here. It works only after the main admin
/// approves the request on the Staff page.
class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _again = TextEditingController();
  bool _hidden = true;
  bool _sent = false;
  String? _error;

  /// The username that the server refused, and what it said about it.
  String? _refused;
  String _refusedText = '';

  @override
  void dispose() {
    for (final c in [_name, _username, _password, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  /// The server saves usernames in small letters.
  String get _cleanUsername => _username.text.trim().toLowerCase();

  bool get _longEnough => _password.text.length >= 8;
  bool get _same => _password.text.isNotEmpty && _password.text == _again.text;

  String? _checkUsername(String value) {
    final text = value.trim();
    if (text.length < 4) return 'Use at least 4 characters';
    if (text.contains(RegExp(r'\s'))) return 'Do not use spaces';
    if (text.toLowerCase() == _refused) return _refusedText;
    return null;
  }

  Future<void> _send() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    try {
      await api.post('/subadmins/register', {
        'name': _name.text.trim(),
        'username': _cleanUsername,
        'password': _password.text,
      });
      if (mounted) setState(() => _sent = true);
    } on ApiException catch (e) {
      if (!mounted) return;
      if (e.status == 409) {
        // The username is taken, so show it under that field.
        _refused = _cleanUsername;
        _refusedText = '${e.message}. Choose another username.';
        _form.currentState!.validate();
      } else {
        setState(() => _error = e.message);
      }
    }
  }

  /// How much of the stall in the picture is built.
  double get _built {
    if (_sent) return 1;
    final done = [
      _name.text.trim().length >= 2,
      _checkUsername(_username.text) == null,
      _longEnough,
      _same,
    ].where((x) => x).length;
    return const [0.14, 0.34, 0.52, 0.74, 0.90][done];
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return EntryPage(
      title: _sent ? 'Your stall is ready' : 'Set up your stall',
      text: _sent
          ? 'Now the main admin has to approve it.'
          : 'It grows with every field you fill in.',
      picture: GrowingStall(progress: _built),
      below: _steps(),
      onBack: () => Navigator.pop(context),
      child: _sent ? _done() : Form(key: _form, child: _fields(wide)),
    );
  }

  Widget _steps() {
    final now = _sent ? 1 : 0;
    const steps = ['Register', 'Wait for approval', 'Log in'];
    return Padding(
      padding: const EdgeInsets.only(top: 20, bottom: 36),
      child: Wrap(spacing: 26, runSpacing: 10, children: [
        for (final (i, step) in steps.indexed)
          Row(mainAxisSize: MainAxisSize.min, children: [
            CircleAvatar(
              radius: 14,
              backgroundColor:
                  i <= now ? AppColors.amber : const Color(0xFF2C4A80),
              foregroundColor: i <= now ? AppColors.night : Colors.white,
              child: i < now
                  ? const Icon(Icons.check, size: 17)
                  : Text('${i + 1}',
                      style: const TextStyle(
                          height: 1.2,
                          fontSize: 15,
                          fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 9),
            Text(step,
                style: TextStyle(
                    color: i == now ? Colors.white : const Color(0xFFC6D6EE),
                    fontSize: 16,
                    fontWeight: i == now ? FontWeight.w700 : FontWeight.w400)),
          ]),
      ]),
    );
  }

  Widget _fields(bool wide) {
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Create your account',
              style: TextStyle(
                  fontSize: 30, height: 1.2, fontWeight: FontWeight.w700)),
          Text(
              wide
                  ? 'All fields are required.'
                  : 'All fields are required. You can log in after the main admin approves your request.',
              style: const TextStyle(color: AppColors.muted, fontSize: 16)),
          const SizedBox(height: 20),
          if (_error != null) ErrorBox(_error!),
          Field(
            label: 'Full name',
            controller: _name,
            maxLength: 100,
            autofill: const [AutofillHints.name],
            onChanged: (_) => setState(() {}),
            validator: (v) => v.trim().length < 2 ? 'Enter your name' : null,
          ),
          Field(
            label: 'Username',
            hint: 'For example priya.patil',
            controller: _username,
            maxLength: 50,
            autofill: const [AutofillHints.newUsername],
            onChanged: (_) => setState(() {}),
            validator: _checkUsername,
          ),
          Field(
            label: 'Password',
            controller: _password,
            obscure: _hidden,
            maxLength: 128,
            autofill: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
            validator: (v) => v.length < 8 ? 'Use at least 8 characters' : null,
            suffix: IconButton(
              tooltip: _hidden ? 'Show passwords' : 'Hide passwords',
              onPressed: () => setState(() => _hidden = !_hidden),
              icon: Icon(_hidden
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
            ),
          ),
          Field(
            label: 'Password again',
            controller: _again,
            obscure: _hidden,
            maxLength: 128,
            autofill: const [AutofillHints.newPassword],
            onChanged: (_) => setState(() {}),
            validator: (v) =>
                v != _password.text ? 'The passwords are different' : null,
          ),
          _rule('At least 8 characters', _longEnough),
          _rule('Both passwords are the same', _same),
          const SizedBox(height: 20),
          BusyButton(label: 'Send request', onPressed: _send),
          const SizedBox(height: 8),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Already approved? Log in'),
          ),
        ],
      ),
    );
  }

  Widget _rule(String text, bool done) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
              size: 18,
              color: done ? AppColors.forest : AppColors.muted,
              semanticLabel: done ? 'Done' : 'Not done yet'),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    color: done ? AppColors.forest : AppColors.muted)),
          ),
        ]),
      );

  Widget _done() {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Align(
          alignment: Alignment.centerLeft,
          child: IconBadge(Icons.hourglass_top_outlined,
              color: AppColors.mint, size: 52),
        ),
        const SizedBox(height: 16),
        const Text('Request sent',
            style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700)),
        const Text(
            'You can log in after the main admin approves your request. Ask them to open the Staff page.',
            style: TextStyle(color: AppColors.muted, fontSize: 16)),
        const SizedBox(height: 16),
        InfoRow('Name', _name.text.trim()),
        InfoRow('Username', _cleanUsername),
        const InfoRow('Status', 'Waiting for approval'),
        const SizedBox(height: 20),
        FilledButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Back to login'),
        ),
      ],
    );
  }
}
