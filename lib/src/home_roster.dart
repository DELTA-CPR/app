import 'package:material_ui/material_ui.dart';

import 'code_cards.dart';
import 'models.dart';
import 'session_controller.dart';

class HomeRoster extends StatelessWidget {
  const HomeRoster({super.key, required this.controller});
  final SessionController controller;

  @override
  Widget build(BuildContext context) {
    final homes =
        controller.mapping?.markers
            .where((m) => m.kind == MarkerKind.spawn)
            .toList() ??
        [];
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: homes.length,
      itemBuilder: (context, index) {
        final home = homes[index];
        return ListTile(
          title: Text(home.name ?? 'Home'),
          subtitle: Text(
            '${home.teamId ?? 'Neutral'} · Marker ${home.markerId}',
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'Print home marker',
                icon: const Icon(Icons.print_outlined),
                onPressed: () => printCard(
                  context,
                  home.name ?? 'Home',
                  marker: home.markerId,
                ),
              ),
              IconButton(
                tooltip: 'Remove home',
                icon: const Icon(Icons.delete_outline),
                onPressed: controller.canRegister && home.spawnPointId != null
                    ? () => controller.removeHome(home.spawnPointId!)
                    : null,
              ),
            ],
          ),
        );
      },
    );
  }
}
