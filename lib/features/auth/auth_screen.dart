import 'package:flutter/material.dart';
import '../../design_system/campus_brand.dart';
import '../../design_system/campus_components.dart';
import '../../design_system/campus_tokens.dart';
import '../../domain/auth_repository.dart';

class AuthScreen extends StatefulWidget {
  final AuthRepository repository;
  const AuthScreen({super.key, required this.repository});
  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _form = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _register = false;
  bool _busy = false;
  String? _message;
  bool _awaitingConfirmation = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _message = null;
      _awaitingConfirmation = false;
    });
    try {
      if (_register) {
        final confirmation =
            await widget.repository.signUp(_email.text.trim(), _password.text);
        if (mounted && confirmation) {
          setState(() {
            _register = false;
            _awaitingConfirmation = true;
            _message =
                'Revisa tu correo para confirmar tu cuenta y luego inicia sesión.';
          });
          _password.clear();
        }
      } else {
        await widget.repository.signIn(_email.text.trim(), _password.text);
      }
    } on AuthFailure catch (error) {
      if (mounted) setState(() => _message = error.message);
    } catch (_) {
      if (mounted)
        setState(
          () =>
              _message = 'No se pudo completar la solicitud. Intenta de nuevo.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _switchMode() {
    setState(() {
      _register = !_register;
      _message = null;
      _awaitingConfirmation = false;
    });
    _password.clear();
    _form.currentState?.reset();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final desktop = CampusBreakpoints.ofWidth(constraints.maxWidth) ==
                  CampusLayout.desktop;
              final gap = desktop ? CampusSpace.xl : CampusSpace.md;
              final pageWidth = (constraints.maxWidth - 2 * gap)
                  .clamp(0.0, desktop ? 1080.0 : 480.0);
              final brandWidth = desktop ? (pageWidth - gap) / 2 : pageWidth;
              return SingleChildScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                padding: EdgeInsets.all(gap),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    minHeight: (constraints.maxHeight - 2 * gap)
                        .clamp(0.0, double.infinity),
                  ),
                  child: Center(
                    child: SizedBox(
                      width: pageWidth,
                      child: Flex(
                        direction: desktop ? Axis.horizontal : Axis.vertical,
                        children: [
                          SizedBox(
                            width: brandWidth,
                            child: _AuthBrand(desktop: desktop),
                          ),
                          SizedBox(width: gap, height: gap),
                          SizedBox(width: brandWidth, child: _fields(context)),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );

  Widget _fields(BuildContext context) => CampusCard(
        child: AutofillGroup(
          child: Form(
            key: _form,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _register ? 'Crea tu cuenta' : 'Inicia sesión',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: CampusSpace.xl),
                TextFormField(
                  controller: _email,
                  enabled: !_busy,
                  decoration: const InputDecoration(
                    labelText: 'Correo electrónico',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    errorMaxLines: 3,
                  ),
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  textInputAction: TextInputAction.next,
                  validator: (value) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$')
                          .hasMatch(value?.trim() ?? '')
                      ? null
                      : 'Ingresa un correo válido.',
                ),
                const SizedBox(height: CampusSpace.md),
                TextFormField(
                  controller: _password,
                  enabled: !_busy,
                  obscureText: true,
                  enableSuggestions: false,
                  autocorrect: false,
                  decoration: const InputDecoration(
                    labelText: 'Contraseña',
                    floatingLabelBehavior: FloatingLabelBehavior.always,
                    errorMaxLines: 3,
                  ),
                  autofillHints: [
                    _register
                        ? AutofillHints.newPassword
                        : AutofillHints.password,
                  ],
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  validator: (value) {
                    if (value == null || value.isEmpty) {
                      return 'Ingresa tu contraseña.';
                    }
                    if (_register && value.length < 8) {
                      return 'Usa al menos 8 caracteres.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: CampusSpace.xl),
                if (_message case final message?) ...[
                  CampusNotice(
                    title: _awaitingConfirmation
                        ? 'Confirma tu cuenta'
                        : 'No se pudo continuar',
                    message: message,
                    tone: _awaitingConfirmation
                        ? CampusTone.info
                        : CampusTone.danger,
                    icon: _awaitingConfirmation
                        ? Icons.mail_outline
                        : Icons.error_outline,
                  ),
                  const SizedBox(height: CampusSpace.md),
                ],
                if (_busy)
                  Semantics(
                    liveRegion: true,
                    child: const LinearProgressIndicator(),
                  ),
                FilledButton(
                  onPressed: _busy ? null : _submit,
                  child: Text(
                    _busy
                        ? 'Espera…'
                        : _register
                            ? 'Crear cuenta'
                            : 'Ingresar',
                  ),
                ),
                const SizedBox(height: CampusSpace.xs),
                TextButton(
                  onPressed: _busy ? null : _switchMode,
                  child:
                      Text(_register ? 'Ya tengo cuenta' : 'Crear una cuenta'),
                ),
              ],
            ),
          ),
        ),
      );
}

/// La marca acompaña al formulario en la misma pantalla de acceso.
class _AuthBrand extends StatelessWidget {
  const _AuthBrand({required this.desktop});

  final bool desktop;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return CampusCard(
      featured: true,
      child: Padding(
        padding: EdgeInsets.all(desktop ? CampusSpace.xl : 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CampusLogo(
              variant: CampusLogoVariant.inverted,
              size: desktop ? 52 : 40,
            ),
            SizedBox(height: desktop ? CampusSpace.xxl : CampusSpace.md),
            Text(
              'Tu vida universitaria, a tu ritmo.',
              style: (desktop ? type.displayLarge : type.titleLarge)!
                  .copyWith(color: CampusColors.lime),
            ),
          ],
        ),
      ),
    );
  }
}
