import 'package:flutter/material.dart';

import '../core/api.dart';
import '../widgets/common.dart';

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
  bool _sent = false;

  @override
  void dispose() {
    for (final c in [_name, _username, _password, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _send() async {
    if (!_form.currentState!.validate()) return;
    final ok = await attempt(context, () async {
      await api.post('/subadmins/register', {
        'name': _name.text.trim(),
        'username': _username.text.trim(),
        'password': _password.text,
      });
    });
    if (ok && mounted) setState(() => _sent = true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Request an account')),
      body: _sent
          ? EmptyState(
              icon: Icons.hourglass_top_outlined,
              title: 'Request sent',
              message:
                  'The main admin has to approve it. After that, log in with the username and password you chose.',
              action: 'Back to login',
              onAction: () => Navigator.pop(context),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Narrow(
                width: 420,
                child: Form(
                  key: _form,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Field(
                        label: 'Full name',
                        controller: _name,
                        validator: (v) =>
                            v.trim().length < 2 ? 'Enter your name' : null,
                      ),
                      Field(
                        label: 'Username',
                        controller: _username,
                        validator: (v) => v.trim().length < 4
                            ? 'Use at least 4 characters'
                            : null,
                      ),
                      Field(
                        label: 'Password',
                        controller: _password,
                        obscure: true,
                        validator: (v) =>
                            v.length < 8 ? 'Use at least 8 characters' : null,
                      ),
                      Field(
                        label: 'Password again',
                        controller: _again,
                        obscure: true,
                        validator: (v) => v != _password.text
                            ? 'The passwords are different'
                            : null,
                      ),
                      BusyButton(label: 'Send request', onPressed: _send),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
