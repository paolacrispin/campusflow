import 'package:flutter/material.dart';

import 'campus_theme.dart';
import 'campus_tokens.dart';

class CampusFormEditor extends StatelessWidget {
  const CampusFormEditor({
    super.key,
    required this.title,
    required this.formKey,
    required this.fields,
    required this.saving,
    required this.saveKey,
    required this.onSave,
    this.error,
    this.saveLabel = 'Guardar',
  });

  final String title;
  final GlobalKey<FormState> formKey;
  final List<Widget> fields;
  final bool saving;
  final Key saveKey;
  final VoidCallback onSave;
  final String? error;
  final String saveLabel;

  static bool validate(GlobalKey<FormState> formKey) {
    final invalid = formKey.currentState!.validateGranularly();
    if (invalid.isEmpty) return true;
    final field = invalid.first.context;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (field.mounted) {
        Scrollable.ensureVisible(
          field,
          duration: const Duration(milliseconds: 180),
          alignment: 0.2,
        );
      }
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return PopScope(
      canPop: !saving,
      child: Dialog(
        insetPadding: const EdgeInsets.all(CampusSpace.sm),
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(CampusSpace.lg),
          child: Theme(
            data: theme.copyWith(
              inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                errorMaxLines: 6,
                constraints: const BoxConstraints(minHeight: 48),
              ),
            ),
            child: Form(
              key: formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: CampusSpace.md,
                children: [
                  Semantics(
                    header: true,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final scale =
                            MediaQuery.textScalerOf(context).scale(16) / 16;
                        final compact =
                            scale > 1.25 && constraints.maxWidth < 300;
                        return Text(
                          title,
                          style: compact
                              ? theme.textTheme.headlineSmall
                              : theme.textTheme.headlineMedium,
                        );
                      },
                    ),
                  ),
                  ...fields,
                  if (saving)
                    const LinearProgressIndicator(semanticsLabel: 'Guardando'),
                  if (error case final message?)
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        message,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: CampusSpace.xs,
                    runSpacing: CampusSpace.xs,
                    children: [
                      TextButton(
                        onPressed: saving ? null : Navigator.of(context).pop,
                        child: const Text('Cancelar'),
                      ),
                      FilledButton(
                        key: saveKey,
                        style: CampusTheme.featuredButton,
                        onPressed: saving ? null : onSave,
                        child: Text(saving ? 'Guardando…' : saveLabel),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CampusFormField extends StatelessWidget {
  const CampusFormField({
    super.key,
    required this.label,
    required this.child,
  });

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        label: label,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: CampusSpace.xs,
          children: [
            ExcludeSemantics(
              child: Text(label, style: Theme.of(context).textTheme.labelLarge),
            ),
            child,
          ],
        ),
      );
}
