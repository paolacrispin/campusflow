import 'package:flutter/material.dart';

import '../../design_system/campus_brand.dart';
import '../../design_system/campus_components.dart';
import '../../design_system/campus_theme.dart';
import '../../design_system/campus_tokens.dart';

class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    required this.onPreferences,
    required this.onSignOut,
  });

  final VoidCallback onPreferences;
  final VoidCallback? onSignOut;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final account = CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: CampusSpace.md,
        children: [
          Row(
            children: [
              const CircleAvatar(
                radius: 26,
                backgroundColor: CampusColors.mint,
                foregroundColor: CampusColors.green,
                child: Icon(Icons.person_outline, size: 28),
              ),
              const SizedBox(width: CampusSpace.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Tu cuenta', style: text.titleLarge),
                    const Text('Sesión iniciada'),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 1),
          Align(
            alignment: Alignment.centerLeft,
            child: OutlinedButton.icon(
              key: const ValueKey('profile-sign-out'),
              style: OutlinedButton.styleFrom(
                foregroundColor: CampusColors.danger,
              ),
              onPressed: onSignOut,
              icon: const Icon(Icons.logout),
              label: Text(
                onSignOut == null ? 'Cerrando sesión…' : 'Cerrar sesión',
              ),
            ),
          ),
        ],
      ),
    );
    final preferences = CampusCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: CampusSpace.sm,
        children: [
          Text('Tu tiempo de estudio', style: text.titleLarge),
          const Text(
            'Configura tu horario, el margen entre actividades y la duración mínima de las sesiones.',
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: FilledButton.icon(
              key: const ValueKey('profile-preferences'),
              style: CampusTheme.featuredButton,
              onPressed: onPreferences,
              icon: const Icon(Icons.tune),
              label: const Text('Preferencias de estudio'),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
                final wide = constraints.maxWidth >= 720 * scale;
                final padding = wide ? CampusSpace.xl : CampusSpace.md;
                return ListView(
                  padding: EdgeInsets.all(padding),
                  children: [
                    CampusCard(
                      featured: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: CampusSpace.sm,
                        children: [
                          const CampusLogo(
                            size: 44,
                            variant: CampusLogoVariant.inverted,
                          ),
                          Text(
                            'Tu vida universitaria, a tu ritmo.',
                            style: text.titleMedium
                                ?.copyWith(color: CampusColors.surface),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: CampusSpace.md),
                    if (wide)
                      Row(
                        spacing: CampusSpace.md,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: preferences),
                          Expanded(child: account),
                        ],
                      )
                    else ...[
                      preferences,
                      const SizedBox(height: CampusSpace.md),
                      account,
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
