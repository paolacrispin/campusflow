import 'dart:async';
import 'package:flutter/material.dart';
import '../../domain/auth_repository.dart';
import 'auth_screen.dart';

class AuthGate extends StatefulWidget {
  final AuthRepository repository;
  final WidgetBuilder signedInBuilder;
  const AuthGate({
    super.key,
    required this.repository,
    required this.signedInBuilder,
  });
  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  late StreamSubscription<AuthUser?> _subscription;
  AuthUser? _user;
  bool _signingOut = false;
  @override
  void initState() {
    super.initState();
    _user = widget.repository.currentUser;
    _subscription = widget.repository.userChanges.listen(
      (user) {
        if (mounted) setState(() => _user = user);
      },
      onError: (Object error) {
        // Callback and request errors do not necessarily invalidate a session.
        // The repository only exposes a current user for a non-expired session.
        if (mounted) setState(() => _user = widget.repository.currentUser);
      },
    );
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  Future<void> _signOut() async {
    setState(() => _signingOut = true);
    try {
      await widget.repository.signOut();
      if (mounted) setState(() => _user = null);
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo cerrar sesión. Intenta de nuevo.'),
          ),
        );
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_user == null) return AuthScreen(repository: widget.repository);
    return Column(
      key: ValueKey(_user!.id),
      children: [
        Material(
          child: SafeArea(
            bottom: false,
            child: Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _signingOut ? null : _signOut,
                child: const Text('Cerrar sesión'),
              ),
            ),
          ),
        ),
        Expanded(child: widget.signedInBuilder(context)),
      ],
    );
  }
}
