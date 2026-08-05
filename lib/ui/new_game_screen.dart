import 'dart:math';

import 'package:flutter/material.dart';

import '../app_controller.dart';
import 'boardroom_theme.dart';
import 'game_screen.dart';

class NewGameScreen extends StatefulWidget {
  const NewGameScreen({super.key, required this.controller});
  final AppController controller;

  @override
  State<NewGameScreen> createState() => _NewGameScreenState();
}

class _NewGameScreenState extends State<NewGameScreen> {
  int _humanSeat = Random().nextInt(12) + 1;
  final Map<int, String> _profileBySeat = {};
  final Map<int, String> _personalityBySeat = {};

  @override
  void initState() {
    super.initState();
    _randomizeProfiles(notify: false);
  }

  void _randomizeProfiles({bool notify = true}) {
    final ids = widget.controller.profiles
        .map((profile) => profile.id)
        .toList();
    if (ids.isEmpty) return;
    for (var seat = 1; seat <= 12; seat++) {
      _profileBySeat[seat] = ids[Random().nextInt(ids.length)];
    }
    if (notify) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) => Scaffold(
        appBar: AppBar(title: const Text('新对局')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 32),
          children: [
            const Text(
              '选择你的座位',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              '身份将在开局时与所有 AI 一起随机发放。',
              style: TextStyle(color: BoardroomColors.textMuted),
            ),
            const SizedBox(height: 22),
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 4,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
              ),
              itemCount: 12,
              itemBuilder: (context, index) {
                final seat = index + 1;
                final selected = seat == _humanSeat;
                return InkWell(
                  onTap: () => setState(() => _humanSeat = seat),
                  borderRadius: BorderRadius.circular(40),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: selected
                          ? BoardroomColors.wine
                          : BoardroomColors.surface,
                      border: Border.all(
                        color: selected
                            ? BoardroomColors.gold
                            : const Color(0xFF37312B),
                        width: selected ? 2 : 1,
                      ),
                    ),
                    child: Center(
                      child: Text(
                        '$seat',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: selected ? BoardroomColors.gold : null,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 28),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI 配置池',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...widget.controller.profiles.map(
                      (profile) => Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.smart_toy_outlined,
                              size: 20,
                              color: BoardroomColors.goldMuted,
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Text(profile.name)),
                            Text(
                              profile.model,
                              style: const TextStyle(
                                color: BoardroomColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      '11 个 AI 座位将从配置池轮换分配，并使用不同人格。',
                      style: TextStyle(
                        color: BoardroomColors.textMuted,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: _randomizeProfiles,
                      icon: const Icon(Icons.shuffle),
                      label: const Text('随机分配模型'),
                    ),
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      title: const Text('逐座位调整'),
                      subtitle: const Text('选择模型配置或编辑人格'),
                      children: [
                        for (var seat = 1; seat <= 12; seat++)
                          if (seat != _humanSeat)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 8),
                              child: Row(
                                children: [
                                  SizedBox(width: 48, child: Text('$seat 号')),
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      key: ValueKey(
                                        'profile-$seat-${_profileBySeat[seat]}',
                                      ),
                                      initialValue: _profileBySeat[seat],
                                      isDense: true,
                                      decoration: const InputDecoration(
                                        labelText: '模型',
                                      ),
                                      items: widget.controller.profiles
                                          .map(
                                            (profile) => DropdownMenuItem(
                                              value: profile.id,
                                              child: Text(
                                                profile.name,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (value) {
                                        if (value != null) {
                                          setState(
                                            () => _profileBySeat[seat] = value,
                                          );
                                        }
                                      },
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: '编辑人格',
                                    onPressed: () => _editPersonality(seat),
                                    icon: Icon(
                                      _personalityBySeat.containsKey(seat)
                                          ? Icons.psychology
                                          : Icons.psychology_outlined,
                                      color: BoardroomColors.goldMuted,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 18),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '十二人标准局',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    SizedBox(height: 10),
                    Text(
                      '4 狼人 · 4 平民 · 预言家 · 女巫 · 猎人 · 守卫',
                      style: TextStyle(
                        color: BoardroomColors.textMuted,
                        height: 1.5,
                      ),
                    ),
                    SizedBox(height: 6),
                    Text(
                      '包含警长、警徽、遗言、自爆与屠边规则',
                      style: TextStyle(color: BoardroomColors.textMuted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: widget.controller.busy ? null : _start,
              icon: widget.controller.busy
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.shield_moon_outlined),
              label: const Text('随机发牌并开局'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _start() async {
    try {
      await widget.controller.createGame(
        humanSeat: _humanSeat,
        profileBySeat: _profileBySeat,
        personalityBySeat: _personalityBySeat,
      );
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => GameScreen(controller: widget.controller),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$e')));
      }
    }
  }

  Future<void> _editPersonality(int seat) async {
    final input = TextEditingController(text: _personalityBySeat[seat] ?? '');
    final value = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('$seat 号 AI 人格'),
        content: TextField(
          controller: input,
          maxLength: 120,
          maxLines: 3,
          decoration: const InputDecoration(hintText: '留空则使用内置人格'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, input.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    input.dispose();
    if (value == null) return;
    setState(() {
      if (value.isEmpty) {
        _personalityBySeat.remove(seat);
      } else {
        _personalityBySeat[seat] = value;
      }
    });
  }
}
