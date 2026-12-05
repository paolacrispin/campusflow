import 'dart:async';
import 'package:flutter/material.dart';
import '../../domain/auth_repository.dart';
import 'auth_screen.dart';

class AuthGate extends StatefulWidget {
  final AuthRepository repository;
  final Widget Function(BuildContext, AuthUser, VoidCallback?) signedInBuilder;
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
  int _sessionRevision = 0;
  @override
  void initState() {
    super.initState();
    _user = widget.repository.currentUser;
    _subscription = widget.repository.userChanges.listen(
      _updateUser,
      onError: (Object error) {
        // Callback and request errors do not necessarily invalidate a session.
        // The repository only exposes a current user for a non-expired session.
        _updateUser(widget.repository.currentUser);
      },
    );
  }

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }

  void _updateUser(AuthUser? user) {
    if (!mounted || _user?.id == user?.id) return;
    setState(() {
      _user = user;
      _sessionRevision++;
      _signingOut = false;
    });
  }

  Future<void> _signOut() async {
    if (_signingOut || _user == null) return;
    final revision = _sessionRevision;
    final userId = _user!.id;
    bool sameSession() => mounted && _sessionRevision == revision;
    setState(() => _signingOut = true);
    try {
      await widget.repository.signOut();
      if (sameSession()) {
        final current = widget.repository.currentUser;
        _updateUser(current?.id == userId ? null : current);
      }
    } catch (_) {
      if (sameSession()) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No se pudo cerrar sesión. Intenta de nuevo.'),
          ),
        );
      }
    } finally {
      if (sameSession()) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = _user;
    if (user == null) return AuthScreen(repository: widget.repository);
    return KeyedSubtree(
      key: ValueKey(user.id),
      child: widget.signedInBuilder(
        context,
        user,
        _signingOut ? null : _signOut,
      ),
    );
  }
}
