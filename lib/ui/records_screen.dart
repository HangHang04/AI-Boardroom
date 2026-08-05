import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../game/models.dart';
import 'boardroom_theme.dart';
import 'game_screen.dart';

class RecordsScreen extends StatelessWidget {
  const RecordsScreen({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('对局记录')),
        body: controller.games.isEmpty
            ? const Center(
                child: Text(
                  '还没有对局记录',
                  style: TextStyle(color: BoardroomColors.textMuted),
                ),
              )
            : ListView.separated(
                padding: const EdgeInsets.all(18),
                itemCount: controller.games.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, index) {
                  final game = controller.games[index];
                  return Card(
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 10,
                      ),
                      leading: Icon(
                        game.phase == GamePhase.gameOver
                            ? Icons.emoji_events_outlined
                            : game.phase == GamePhase.abandoned
                            ? Icons.block
                            : Icons.timelapse,
                        color: BoardroomColors.gold,
                      ),
                      title: Text(
                        _title(game),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      subtitle: Text(
                        '${game.createdAt.toLocal().toString().substring(0, 16)} · 你是${game.human.role.label}',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () {
                        controller.openGame(game);
                        Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => GameScreen(
                              controller: controller,
                              replayOnly:
                                  game.phase == GamePhase.gameOver ||
                                  game.phase == GamePhase.abandoned,
                            ),
                          ),
                        );
                      },
                    ),
                  );
                },
              ),
      ),
    );
  }

  String _title(GameState game) {
    if (game.phase == GamePhase.abandoned) return '已放弃 · 第 ${game.day} 天';
    if (game.phase != GamePhase.gameOver) return '进行中 · ${game.phase.label}';
    return game.winner == TeamAlignment.town ? '好人阵营获胜' : '狼人阵营获胜';
  }
}
