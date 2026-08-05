import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../game/models.dart';
import 'boardroom_theme.dart';
import 'game_screen.dart';
import 'new_game_screen.dart';
import 'profile_screen.dart';
import 'records_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key, required this.controller});
  final AppController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        if (controller.loading) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        final active = controller.currentGame;
        return Scaffold(
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 24, 22, 32),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: BoardroomColors.surface,
                          borderRadius: BorderRadius.circular(15),
                          border: Border.all(color: BoardroomColors.goldMuted),
                        ),
                        child: const Icon(
                          Icons.shield_moon_outlined,
                          color: BoardroomColors.gold,
                        ),
                      ),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'AI BOARDROOM',
                              style: TextStyle(
                                letterSpacing: 2.4,
                                fontWeight: FontWeight.w700,
                                color: BoardroomColors.gold,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              '暗夜议会',
                              style: TextStyle(
                                fontSize: 25,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        tooltip: 'API 配置',
                        onPressed: () => _open(
                          context,
                          ProfileScreen(controller: controller),
                        ),
                        icon: const Icon(Icons.tune),
                      ),
                    ],
                  ),
                  const SizedBox(height: 40),
                  const Text(
                    '十二人入席，\n你能相信谁？',
                    style: TextStyle(
                      fontSize: 34,
                      height: 1.25,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '一名真人，十一名 AI。每一次发言、怀疑与背叛，都只发生在文字里。',
                    style: TextStyle(
                      color: BoardroomColors.textMuted,
                      height: 1.6,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 34),
                  if (active != null)
                    _ActiveGameCard(
                      game: active,
                      onTap: () =>
                          _open(context, GameScreen(controller: controller)),
                    ),
                  if (active != null) const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: controller.busy
                        ? null
                        : () async {
                            if (controller.profiles.isEmpty) {
                              await _open(
                                context,
                                ProfileScreen(controller: controller),
                              );
                            } else {
                              await _open(
                                context,
                                NewGameScreen(controller: controller),
                              );
                            }
                          },
                    icon: const Icon(Icons.add_circle_outline),
                    label: Text(
                      controller.profiles.isEmpty ? '先配置 AI API' : '开始新对局',
                    ),
                  ),
                  const SizedBox(height: 14),
                  OutlinedButton.icon(
                    onPressed: () =>
                        _open(context, RecordsScreen(controller: controller)),
                    icon: const Icon(Icons.history),
                    label: Text('对局记录 · ${controller.games.length}'),
                  ),
                  const SizedBox(height: 32),
                  _StatusRow(
                    icon: Icons.key_outlined,
                    title: '模型配置',
                    value: '${controller.profiles.length} 个',
                  ),
                  const Divider(height: 28),
                  const _StatusRow(
                    icon: Icons.phone_android,
                    title: '运行方式',
                    value: '本地直连',
                  ),
                  const Divider(height: 28),
                  const _StatusRow(
                    icon: Icons.lock_outline,
                    title: '密钥保护',
                    value: 'Android Keystore',
                  ),
                  if (controller.error != null) ...[
                    const SizedBox(height: 24),
                    Text(
                      controller.error!,
                      style: const TextStyle(color: BoardroomColors.danger),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _open(BuildContext context, Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
}

class _ActiveGameCard extends StatelessWidget {
  const _ActiveGameCard({required this.game, required this.onTap});
  final GameState game;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  color: BoardroomColors.wine,
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${game.day}',
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      '继续上次对局',
                      style: TextStyle(
                        color: BoardroomColors.gold,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      '第 ${game.day} 天 · ${game.phase.label}',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.title,
    required this.value,
  });
  final IconData icon;
  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 21, color: BoardroomColors.goldMuted),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            title,
            style: const TextStyle(color: BoardroomColors.textMuted),
          ),
        ),
        Text(value),
      ],
    );
  }
}
