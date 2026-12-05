import 'package:dabe_student_planner/design_system/campus_brand.dart';
import 'package:dabe_student_planner/design_system/campus_components.dart';
import 'package:dabe_student_planner/design_system/campus_theme.dart';
import 'package:dabe_student_planner/design_system/campus_tokens.dart';
import 'package:flutter/material.dart';

import 'support/design_system_examples.dart';

void main() => runApp(const CampusGalleryApp());

class CampusGalleryApp extends StatelessWidget {
  const CampusGalleryApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'CampusFlow · Galería del sistema de diseño',
        theme: CampusTheme.light,
        debugShowCheckedModeBanner: false,
        home: const _Gallery(),
      );
}

enum _Section {
  identity('Identidad', Icons.palette_outlined),
  components('Componentes', Icons.widgets_outlined),
  states('Estados', Icons.feedback_outlined),
  navigation('Navegación y agenda', Icons.calendar_month_outlined);

  const _Section(this.label, this.icon);
  final String label;
  final IconData icon;
}

class _Gallery extends StatefulWidget {
  const _Gallery();

  @override
  State<_Gallery> createState() => _GalleryState();
}

class _GalleryState extends State<_Gallery> {
  final _catalog = GlobalKey();
  var _section = _Section.identity;

  void _openComponents() {
    setState(() => _section = _Section.components);
    Scrollable.ensureVisible(_catalog.currentContext!);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final layout = CampusBreakpoints.ofWidth(constraints.maxWidth);
              final horizontal = switch (layout) {
                CampusLayout.mobile => CampusSpace.md,
                CampusLayout.tablet => CampusSpace.xl,
                CampusLayout.desktop => CampusSpace.xxxl,
              };
              return SingleChildScrollView(
                key: const ValueKey('gallery-scroll'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ColoredBox(
                      color: CampusColors.surface,
                      child: _PageWidth(
                        padding: EdgeInsets.symmetric(
                          horizontal: horizontal,
                          vertical: CampusSpace.md,
                        ),
                        child: const Align(
                          alignment: Alignment.centerLeft,
                          child: CampusLogo(size: 44),
                        ),
                      ),
                    ),
                    _PageWidth(
                      padding: EdgeInsets.fromLTRB(
                        horizontal,
                        CampusSpace.xl,
                        horizontal,
                        CampusSpace.xxxl,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _GalleryHero(
                            layout: layout,
                            onExplore: _openComponents,
                          ),
                          const SizedBox(height: CampusSpace.xl),
                          Wrap(
                            key: _catalog,
                            spacing: CampusSpace.xs,
                            runSpacing: CampusSpace.xs,
                            children: [
                              for (final section in _Section.values)
                                ChoiceChip(
                                  label: Text(section.label),
                                  avatar: Icon(section.icon, size: 18),
                                  selected: _section == section,
                                  showCheckmark: false,
                                  onSelected: (_) =>
                                      setState(() => _section = section),
                                ),
                            ],
                          ),
                          const SizedBox(height: CampusSpace.xl),
                          switch (_section) {
                            _Section.identity => const _Identity(),
                            _Section.components => const ComponentsExample(),
                            _Section.states => const StatesExample(),
                            _Section.navigation => const NavigationExample(),
                          },
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      );
}

class _PageWidth extends StatelessWidget {
  const _PageWidth({required this.padding, required this.child});
  final EdgeInsets padding;
  final Widget child;

  @override
  Widget build(BuildContext context) => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Padding(padding: padding, child: child),
        ),
      );
}

class _GalleryHero extends StatelessWidget {
  const _GalleryHero({required this.layout, required this.onExplore});
  final CampusLayout layout;
  final VoidCallback onExplore;

  @override
  Widget build(BuildContext context) {
    final typography = Theme.of(context).textTheme;
    final desktop = layout == CampusLayout.desktop;
    return CampusCard(
      featured: true,
      child: Padding(
        padding: EdgeInsets.all(desktop ? CampusSpace.xl : CampusSpace.xxs),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Sistema de diseño',
                    style: typography.labelLarge!.copyWith(
                      color: CampusColors.lime,
                    ),
                  ),
                  const SizedBox(height: CampusSpace.xs),
                  Text(
                    'Tu vida universitaria,\na tu ritmo.',
                    style: (desktop
                            ? typography.displayLarge
                            : typography.headlineLarge)!
                        .copyWith(color: CampusColors.surface),
                  ),
                  const SizedBox(height: CampusSpace.sm),
                  const Text('Explora la interfaz con datos sintéticos.'),
                  const SizedBox(height: CampusSpace.lg),
                  FilledButton.icon(
                    icon: const Icon(Icons.arrow_downward_rounded),
                    label: const Text('Explorar componentes'),
                    style: CampusTheme.featuredButton,
                    onPressed: onExplore,
                  ),
                ],
              ),
            ),
            if (desktop) ...[
              const SizedBox(width: CampusSpace.xxl),
              const ExcludeSemantics(
                child: CampusLogo(variant: CampusLogoVariant.square, size: 144),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Identity extends StatelessWidget {
  const _Identity();

  static const _colors = [
    ('Campus Green', '#126448', CampusColors.green),
    ('Flow Emerald', '#19805A', CampusColors.emerald),
    ('Academic Lime', '#C8EE91', CampusColors.lime),
    ('Deep Forest', '#18392D', CampusColors.forest),
    ('Soft Mint', '#E3F3E9', CampusColors.mint),
    ('Campus Canvas', '#F5F7F5', CampusColors.canvas),
    ('Superficie', '#FFFFFF', CampusColors.surface),
    ('Texto secundario', '#5E7064', CampusColors.secondaryText),
    ('Borde', '#DCE6DE', CampusColors.border),
  ];
  static const _complements = [
    ('Lima suave', '#E9F4D3', CampusColors.softLime),
    ('Azul', '#DFE6FA', CampusColors.softBlue),
    ('Lavanda', '#EEE2F5', CampusColors.lavender),
    ('Ámbar', '#FCEBCF', CampusColors.amber),
    ('Rosa', '#FBE8EB', CampusColors.pink),
    ('Celeste', '#DCEEF5', CampusColors.sky),
  ];

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return GalleryPanels(
      children: [
        GalleryPanel(
          title: 'Paleta cromática',
          icon: Icons.palette_outlined,
          children: [
            const _Swatches(entries: _colors),
            const SizedBox(height: CampusSpace.lg),
            Text('Colores semánticos', style: type.titleMedium),
            const SizedBox(height: CampusSpace.sm),
            const Wrap(
              spacing: CampusSpace.xs,
              runSpacing: CampusSpace.xs,
              children: [
                CampusStatusChip(
                  label: 'Éxito',
                  icon: Icons.check_circle_outline,
                  tone: CampusTone.success,
                ),
                CampusStatusChip(
                  label: 'Advertencia',
                  icon: Icons.warning_amber_outlined,
                  tone: CampusTone.warning,
                ),
                CampusStatusChip(
                  label: 'Error',
                  icon: Icons.error_outline,
                  tone: CampusTone.danger,
                ),
                CampusStatusChip(
                  label: 'Información',
                  icon: Icons.info_outline,
                  tone: CampusTone.info,
                ),
              ],
            ),
            const SizedBox(height: CampusSpace.lg),
            Text('Fondos complementarios', style: type.titleMedium),
            const SizedBox(height: CampusSpace.sm),
            const _Swatches(entries: _complements),
          ],
        ),
        GalleryPanel(
          title: 'Tipografía y geometría',
          icon: Icons.text_fields_rounded,
          children: [
            Text('Plus Jakarta Sans', style: type.headlineLarge),
            const Text('Títulos · 600 y 700'),
            const SizedBox(height: CampusSpace.lg),
            Text('Inter', style: type.titleSmall),
            const Text('Interfaz · 400, 500 y 600'),
            const Divider(height: CampusSpace.xxl),
            Text('Título de pantalla · 28/36', style: type.headlineLarge),
            Text('Título de sección · 20/28', style: type.headlineSmall),
            Text('Título de tarjeta · 18/26', style: type.titleMedium),
            Text('Cuerpo · 16/24', style: type.bodyMedium),
            Text('Texto secundario · 14/20', style: type.bodySmall),
            Text('Etiqueta · 12/16', style: type.labelMedium),
            const Divider(height: CampusSpace.xxl),
            const Text('Espaciado'),
            const SizedBox(height: CampusSpace.xs),
            Wrap(
              spacing: CampusSpace.sm,
              runSpacing: CampusSpace.xs,
              children: [
                for (final size in [
                  CampusSpace.xxs,
                  CampusSpace.xs,
                  CampusSpace.sm,
                  CampusSpace.md,
                  CampusSpace.lg,
                  CampusSpace.xl,
                  CampusSpace.xxl,
                  CampusSpace.xxxl,
                ])
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      SizedBox(
                        width: size,
                        height: CampusSpace.xs,
                        child: const ColoredBox(color: CampusColors.emerald),
                      ),
                      Text('${size.toInt()}', style: type.labelMedium),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: CampusSpace.md),
            const Text('Radios de controles, tarjetas y destacados'),
            const SizedBox(height: CampusSpace.xs),
            Wrap(
              spacing: CampusSpace.xs,
              runSpacing: CampusSpace.xs,
              children: [
                for (final radius in [
                  CampusRadius.control,
                  CampusRadius.card,
                  CampusRadius.featured,
                ])
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: CampusColors.mint,
                      borderRadius: BorderRadius.circular(radius),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: CampusSpace.md,
                        vertical: CampusSpace.sm,
                      ),
                      child: Text('${radius.toInt()} px'),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const GalleryPanel(
          title: 'Logotipo conceptual',
          icon: Icons.school_outlined,
          children: [
            Text('Variantes pendientes de aprobación definitiva.'),
            SizedBox(height: CampusSpace.md),
            _LogoSample('Horizontal', CampusLogoVariant.horizontal),
            _LogoSample('Icono cuadrado', CampusLogoVariant.square),
            _LogoSample('Monocromática', CampusLogoVariant.monochrome),
            _LogoSample('Invertida', CampusLogoVariant.inverted),
          ],
        ),
      ],
    );
  }
}

class _LogoSample extends StatelessWidget {
  const _LogoSample(this.label, this.variant);
  final String label;
  final CampusLogoVariant variant;

  @override
  Widget build(BuildContext context) {
    final dark = variant == CampusLogoVariant.inverted;
    return Container(
      margin: const EdgeInsets.only(bottom: CampusSpace.xs),
      padding: const EdgeInsets.all(CampusSpace.sm),
      decoration: BoxDecoration(
        color: dark ? CampusColors.forest : CampusColors.canvas,
        borderRadius: BorderRadius.circular(CampusRadius.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium!.copyWith(
                  color: dark ? CampusColors.surface : CampusColors.forest,
                ),
          ),
          const SizedBox(height: CampusSpace.xs),
          CampusLogo(variant: variant),
        ],
      ),
    );
  }
}

class _Swatches extends StatelessWidget {
  const _Swatches({required this.entries});
  final List<(String, String, Color)> entries;

  @override
  Widget build(BuildContext context) {
    final type = Theme.of(context).textTheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
        final columns = (constraints.maxWidth / (144 * scale)).floor().clamp(
              1,
              3,
            );
        final width =
            (constraints.maxWidth - (columns - 1) * CampusSpace.xs) / columns;
        return Wrap(
          spacing: CampusSpace.xs,
          runSpacing: CampusSpace.sm,
          children: [
            for (final (name, hex, color) in entries)
              SizedBox(
                width: width,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      height: CampusSpace.xxxl,
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(
                          CampusRadius.control,
                        ),
                        border: Border.all(color: CampusColors.border),
                      ),
                    ),
                    const SizedBox(height: CampusSpace.xxs),
                    Text(name, style: type.labelLarge),
                    Text(hex, style: type.labelMedium),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}
