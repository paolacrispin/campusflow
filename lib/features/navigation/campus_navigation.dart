import 'package:flutter/material.dart';

import '../../design_system/campus_brand.dart';
import '../../design_system/campus_tokens.dart';

enum CampusDestination {
  today('Hoy', Icons.today_outlined),
  tasks('Tareas', Icons.checklist),
  agenda('Agenda', Icons.calendar_month_outlined),
  subjects('Materias', Icons.menu_book_outlined);

  const CampusDestination(this.label, this.icon);
  final String label;
  final IconData icon;
}

enum AgendaView {
  day('Mi día', Icons.today_outlined),
  week('Horario semanal', Icons.view_week_outlined);

  const AgendaView(this.label, this.icon);
  final String label;
  final IconData icon;
}

class CampusNavigation extends StatelessWidget {
  const CampusNavigation({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.useRail,
  });

  final CampusDestination selected;
  final ValueChanged<CampusDestination> onSelected;
  final bool useRail;

  void _select(int index) => onSelected(CampusDestination.values[index]);

  @override
  Widget build(BuildContext context) {
    if (useRail) {
      return NavigationRail(
        selectedIndex: selected.index,
        onDestinationSelected: _select,
        labelType: NavigationRailLabelType.all,
        scrollable: true,
        destinations: [
          for (final destination in CampusDestination.values)
            NavigationRailDestination(
              icon: Icon(destination.icon),
              label: Text(destination.label),
            ),
        ],
      );
    }
    return NavigationBar(
      selectedIndex: selected.index,
      onDestinationSelected: _select,
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      destinations: [
        for (final destination in CampusDestination.values)
          NavigationDestination(
            icon: Icon(destination.icon),
            label: destination.label,
          ),
      ],
    );
  }
}

class AgendaViewPicker extends StatelessWidget {
  const AgendaViewPicker({
    super.key,
    required this.selected,
    required this.onSelected,
    required this.onPreferences,
  });

  final AgendaView selected;
  final ValueChanged<AgendaView> onSelected;
  final VoidCallback onPreferences;

  @override
  Widget build(BuildContext context) => Material(
        color: CampusColors.surface,
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: CampusSpace.md,
            vertical: CampusSpace.xxs,
          ),
          child: Wrap(
            spacing: CampusSpace.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final view in AgendaView.values)
                ChoiceChip(
                  key: ValueKey(view),
                  avatar: Icon(view.icon, size: 18),
                  label: Text(view.label),
                  selected: view == selected,
                  showCheckmark: false,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.all(
                      Radius.circular(CampusRadius.control),
                    ),
                  ),
                  onSelected: (_) => onSelected(view),
                ),
              IconButton(
                tooltip: 'Preferencias de estudio',
                onPressed: onPreferences,
                icon: const Icon(Icons.tune),
              ),
            ],
          ),
        ),
      );
}

class CampusHeader extends StatelessWidget implements PreferredSizeWidget {
  const CampusHeader({
    super.key,
    required this.onPreferences,
    required this.onSignOut,
  });

  final VoidCallback onPreferences;
  final VoidCallback? onSignOut;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final narrow =
        MediaQuery.sizeOf(context).width < 420 && scaler.scale(18) > 26;
    return AppBar(
      automaticallyImplyLeading: false,
      titleSpacing: CampusSpace.md,
      backgroundColor: CampusColors.surface,
      title: CampusLogo(
        size: 36,
        variant:
            narrow ? CampusLogoVariant.square : CampusLogoVariant.horizontal,
      ),
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: CampusSpace.md),
          child: MenuAnchor(
            menuChildren: [
              MenuItemButton(
                leadingIcon: const Icon(Icons.tune),
                onPressed: onPreferences,
                child: const Text('Preferencias de estudio'),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.logout),
                onPressed: onSignOut,
                child: Text(
                  onSignOut == null ? 'Cerrando sesión…' : 'Cerrar sesión',
                ),
              ),
            ],
            builder: (context, controller, _) => OutlinedButton.icon(
              onPressed: () =>
                  controller.isOpen ? controller.close() : controller.open(),
              icon: const Icon(Icons.account_circle_outlined),
              label: const Text('Perfil'),
            ),
          ),
        ),
      ],
    );
  }
}
