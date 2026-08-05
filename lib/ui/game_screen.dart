import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app_controller.dart';
import '../game/game_engine.dart';
import '../game/models.dart';
import '../game/projections.dart';
import 'boardroom_theme.dart';

class GameScreen extends StatefulWidget {
  const GameScreen({
    super.key,
    required this.controller,
    this.replayOnly = false,
  });
  final AppController controller;
  final bool replayOnly;

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> {
  final _speech = TextEditingController();
  int? _target;
  String? _choice;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!widget.replayOnly) widget.controller.setGameScreenActive(true);
    });
  }

  @override
  void dispose() {
    widget.controller.setGameScreenActive(false);
    _speech.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final view = widget.controller.humanView;
        if (view == null) {
          return const Scaffold(body: Center(child: Text('对局不存在')));
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(view.title),
            actions: [
              IconButton(
                tooltip: '规则信息',
                onPressed: () => _showRules(context, view),
                icon: const Icon(Icons.info_outline),
              ),
              if (!widget.replayOnly &&
                  view.phase != HumanVisiblePhase.gameOver &&
                  view.phase != HumanVisiblePhase.abandoned)
                PopupMenuButton<String>(
                  onSelected: (_) => _abandon(context),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'abandon', child: Text('放弃本局')),
                  ],
                ),
            ],
          ),
          body: SafeArea(
            top: false,
            child: Column(
              children: [
                _SafePhaseRail(view: view),
                Expanded(
                  child: CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: _RoundTable(view: view)),
                      const SliverToBoxAdapter(
                        child: _SectionHeader(title: '历史记录'),
                      ),
                      if (view.logs.isEmpty)
                        const SliverToBoxAdapter(
                          child: Padding(
                            padding: EdgeInsets.all(28),
                            child: Center(
                              child: Text(
                                '等待第一条记录',
                                style: TextStyle(
                                  color: BoardroomColors.textMuted,
                                ),
                              ),
                            ),
                          ),
                        )
                      else
                        SliverList.builder(
                          itemCount: view.logs.length,
                          itemBuilder: (context, index) =>
                              _LogRow(log: view.logs[index], seats: view.seats),
                        ),
                      const SliverToBoxAdapter(child: SizedBox(height: 18)),
                    ],
                  ),
                ),
                if (!widget.replayOnly)
                  _ActionPanel(
                    controller: widget.controller,
                    view: view,
                    speech: _speech,
                    target: _target,
                    choice: _choice,
                    onTargetChanged: (value) => setState(() => _target = value),
                    onChoiceChanged: (value) => setState(() => _choice = value),
                    onSubmit: _submit,
                    onExplode: _explode,
                    onSwitchProfile: _switchFailedProfile,
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _submit() async {
    final view = widget.controller.humanView;
    final action = view?.action;
    if (action == null) return;
    final selectedChoice = _choice ?? _defaultChoice(action.phase);
    try {
      await widget.controller.advance(
        humanCommand: GameCommand(
          text: _speech.text,
          targetSeat: _target,
          choice: selectedChoice,
        ),
      );
      _speech.clear();
      if (mounted) {
        setState(() {
          _target = null;
          _choice = null;
        });
      }
    } catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$exception')));
      }
    }
  }

  String? _defaultChoice(GamePhase phase) => switch (phase) {
    GamePhase.sheriffSignup => 'candidate',
    GamePhase.speechOrderChoice => 'clockwise',
    GamePhase.nightWitch => 'pass',
    _ => 'pass',
  };

  Future<void> _explode() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('立即自爆？'),
        content: const Text('自爆会终止当前所有白天流程，你将出局并立即进入夜晚。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认自爆'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await widget.controller.explodeHuman();
    } catch (exception) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('$exception')));
      }
    }
  }

  Future<void> _switchFailedProfile() async {
    final profileId = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('切换失败 AI 的配置'),
        children: widget.controller.profiles
            .map(
              (profile) => SimpleDialogOption(
                onPressed: () => Navigator.pop(context, profile.id),
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(
                    Icons.smart_toy_outlined,
                    color: BoardroomColors.gold,
                  ),
                  title: Text(profile.name),
                  subtitle: Text(profile.model),
                ),
              ),
            )
            .toList(),
      ),
    );
    if (profileId != null) {
      await widget.controller.assignFailedActorProfile(profileId);
    }
  }

  Future<void> _abandon(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('放弃本局？'),
        content: const Text('当前进度会保留在对局记录中，但不能继续。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认放弃'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.controller.abandonCurrentGame();
      if (context.mounted) Navigator.pop(context);
    }
  }

  void _showRules(BuildContext context, HumanGameView view) {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(22, 4, 22, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              '你的身份',
              style: TextStyle(color: BoardroomColors.textMuted),
            ),
            const SizedBox(height: 6),
            Text(
              view.humanRole,
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: BoardroomColors.gold,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              '4 狼人 · 4 平民 · 预言家 · 女巫 · 猎人 · 守卫',
              style: TextStyle(height: 1.6),
            ),
            const SizedBox(height: 8),
            const Text(
              '夜间行动者和角色阶段不会显示。警长选择发言方向并末置位；每段公开发言后都会触发可用技能反应。',
              style: TextStyle(color: BoardroomColors.textMuted, height: 1.6),
            ),
          ],
        ),
      ),
    );
  }
}

class _SafePhaseRail extends StatelessWidget {
  const _SafePhaseRail({required this.view});
  final HumanGameView view;

  @override
  Widget build(BuildContext context) {
    if (view.isNight) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFF292522))),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.dark_mode_outlined,
              size: 18,
              color: BoardroomColors.gold,
            ),
            SizedBox(width: 8),
            Text('夜间信息已隐藏', style: TextStyle(color: BoardroomColors.textMuted)),
          ],
        ),
      );
    }
    const labels = ['报名', '竞选', '讨论', '投票'];
    final current = switch (view.phase) {
      HumanVisiblePhase.sheriffSignup => 0,
      HumanVisiblePhase.sheriffCampaign || HumanVisiblePhase.sheriffVote => 1,
      HumanVisiblePhase.dawn ||
      HumanVisiblePhase.speechOrderChoice ||
      HumanVisiblePhase.dayDiscussion ||
      HumanVisiblePhase.postSpeechReaction => 2,
      HumanVisiblePhase.dayVote ||
      HumanVisiblePhase.voteReveal ||
      HumanVisiblePhase.lastWords ||
      HumanVisiblePhase.badgeTransfer => 3,
      _ => 0,
    };
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFF292522))),
      ),
      child: Row(
        children: List.generate(labels.length, (index) {
          final active = index <= current;
          return Expanded(
            child: Row(
              children: [
                Container(
                  width: 25,
                  height: 25,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active
                        ? BoardroomColors.wine
                        : BoardroomColors.surfaceHigh,
                    border: Border.all(
                      color: active
                          ? BoardroomColors.gold
                          : const Color(0xFF4A4642),
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(fontSize: 11),
                    ),
                  ),
                ),
                if (index != labels.length - 1)
                  Expanded(
                    child: Container(
                      height: 1,
                      color: active
                          ? BoardroomColors.goldMuted
                          : const Color(0xFF34302E),
                    ),
                  ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _RoundTable extends StatelessWidget {
  const _RoundTable({required this.view});
  final HumanGameView view;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = math.min(constraints.maxWidth, 390.0);
        final board = size - 24;
        const seatSize = 58.0;
        final radius = board * 0.37;
        final center = board / 2;
        return Center(
          child: SizedBox(
            width: board,
            height: board,
            child: Stack(
              children: [
                Positioned(
                  left: center - board * 0.24,
                  top: center - board * 0.24,
                  child: Container(
                    width: board * 0.48,
                    height: board * 0.48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF121212),
                      border: Border.all(
                        color: const Color(0xFF3A3024),
                        width: 2,
                      ),
                      boxShadow: const [
                        BoxShadow(color: Colors.black54, blurRadius: 18),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          view.isNight
                              ? Icons.dark_mode_outlined
                              : Icons.shield_moon_outlined,
                          color: BoardroomColors.goldMuted,
                          size: 38,
                        ),
                        const SizedBox(height: 7),
                        Text(
                          view.isNight ? 'NIGHT IN PROGRESS' : 'AI BOARDROOM',
                          style: const TextStyle(
                            fontSize: 9,
                            letterSpacing: 1.4,
                            color: BoardroomColors.goldMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                for (var index = 0; index < view.seats.length; index++)
                  Positioned(
                    left:
                        center +
                        radius * math.sin(index * math.pi * 2 / 12) -
                        seatSize / 2,
                    top:
                        center -
                        radius * math.cos(index * math.pi * 2 / 12) -
                        seatSize / 2,
                    child: _SeatBadge(player: view.seats[index]),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SeatBadge extends StatelessWidget {
  const _SeatBadge({required this.player});
  final PublicSeatView player;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 58,
      height: 66,
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: player.alive
                  ? BoardroomColors.surface
                  : const Color(0xFF141414),
              border: Border.all(
                color: player.isHuman
                    ? BoardroomColors.gold
                    : player.sheriff
                    ? BoardroomColors.wineBright
                    : player.candidate
                    ? BoardroomColors.goldMuted
                    : const Color(0xFF554A3A),
                width: player.isHuman ? 2 : 1,
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                Text(
                  '${player.seat}',
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: player.alive
                        ? BoardroomColors.text
                        : const Color(0xFF69645F),
                  ),
                ),
                if (!player.alive)
                  const Positioned(
                    right: 2,
                    top: 2,
                    child: Icon(
                      Icons.close,
                      size: 13,
                      color: BoardroomColors.textMuted,
                    ),
                  ),
                if (player.sheriff)
                  const Positioned(
                    right: 0,
                    bottom: 0,
                    child: Icon(
                      Icons.star,
                      size: 14,
                      color: BoardroomColors.gold,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 3),
          Text(
            player.roleLabel ?? (player.isHuman ? '你' : player.name),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 10,
              color: player.isHuman
                  ? BoardroomColors.gold
                  : BoardroomColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
    child: Row(
      children: [
        const Expanded(child: Divider()),
        const SizedBox(width: 12),
        Text(
          title,
          style: const TextStyle(
            fontFamily: 'serif',
            color: BoardroomColors.gold,
            letterSpacing: 1.5,
          ),
        ),
        const SizedBox(width: 12),
        const Expanded(child: Divider()),
      ],
    ),
  );
}

class _LogRow extends StatelessWidget {
  const _LogRow({required this.log, required this.seats});
  final GameLog log;
  final List<PublicSeatView> seats;

  @override
  Widget build(BuildContext context) {
    final player = log.seat == null
        ? null
        : seats.where((seat) => seat.seat == log.seat).firstOrNull;
    final private = log.privateToSeat != null;
    final vote = log.kind == 'voteSummary';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: Color(0xFF292624))),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CircleAvatar(
              radius: 18,
              backgroundColor: private
                  ? const Color(0xFF33291B)
                  : const Color(0xFF211F1E),
              foregroundColor: private || vote
                  ? BoardroomColors.gold
                  : BoardroomColors.text,
              child: Icon(
                vote
                    ? Icons.how_to_vote_outlined
                    : log.seat == null
                    ? Icons.info_outline
                    : Icons.person_outline,
                size: 18,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          vote
                              ? '投票公示'
                              : private
                              ? '仅你可见'
                              : player == null
                              ? '系统'
                              : '${player.seat} 号 ${player.name}',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: private || vote
                                ? BoardroomColors.gold
                                : null,
                          ),
                        ),
                      ),
                      Text(
                        '${log.createdAt.hour.toString().padLeft(2, '0')}:${log.createdAt.minute.toString().padLeft(2, '0')}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: BoardroomColors.textMuted,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(log.text, style: const TextStyle(height: 1.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActionPanel extends StatelessWidget {
  const _ActionPanel({
    required this.controller,
    required this.view,
    required this.speech,
    required this.target,
    required this.choice,
    required this.onTargetChanged,
    required this.onChoiceChanged,
    required this.onSubmit,
    required this.onExplode,
    required this.onSwitchProfile,
  });

  final AppController controller;
  final HumanGameView view;
  final TextEditingController speech;
  final int? target;
  final String? choice;
  final ValueChanged<int?> onTargetChanged;
  final ValueChanged<String?> onChoiceChanged;
  final Future<void> Function() onSubmit;
  final Future<void> Function() onExplode;
  final Future<void> Function() onSwitchProfile;

  @override
  Widget build(BuildContext context) {
    if (view.phase == HumanVisiblePhase.gameOver ||
        view.phase == HumanVisiblePhase.abandoned) {
      return _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              view.winner == TeamAlignment.town
                  ? '好人阵营获胜'
                  : view.winner == TeamAlignment.wolves
                  ? '狼人阵营获胜'
                  : '对局已结束',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: BoardroomColors.gold,
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: () => Navigator.pop(context),
              icon: const Icon(Icons.history),
              label: const Text('返回对局记录'),
            ),
          ],
        ),
      );
    }

    final action = view.action;
    final children = <Widget>[];
    if (view.canExplode) {
      children.add(
        OutlinedButton.icon(
          onPressed: onExplode,
          icon: const Icon(Icons.bolt, color: BoardroomColors.danger),
          label: const Text(
            '立即自爆并天黑',
            style: TextStyle(color: BoardroomColors.danger),
          ),
          style: OutlinedButton.styleFrom(
            side: const BorderSide(color: BoardroomColors.danger),
          ),
        ),
      );
      children.add(const SizedBox(height: 10));
    }

    if (view.automationFailure != null) {
      children.add(
        Text(
          view.automationFailure!,
          style: const TextStyle(color: BoardroomColors.danger),
        ),
      );
      children.add(const SizedBox(height: 10));
      children.add(
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton.icon(
              onPressed: controller.retryAutomation,
              icon: const Icon(Icons.refresh),
              label: const Text('重试'),
            ),
            TextButton.icon(
              onPressed: onSwitchProfile,
              icon: const Icon(Icons.swap_horiz),
              label: const Text('切换配置'),
            ),
            FilledButton.tonalIcon(
              onPressed: controller.useFallbackForFailure,
              icon: const Icon(Icons.casino_outlined),
              label: const Text('随机合法行动'),
            ),
          ],
        ),
      );
      return _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }

    if (action == null) {
      children.add(
        Row(
          children: [
            if (view.automationRunning)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              const Icon(
                Icons.hourglass_bottom,
                color: BoardroomColors.goldMuted,
              ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                view.statusText,
                style: const TextStyle(
                  color: BoardroomColors.gold,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
      return _panel(
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }

    children.add(
      Text(
        action.label,
        style: const TextStyle(
          fontWeight: FontWeight.w700,
          color: BoardroomColors.gold,
        ),
      ),
    );
    if (action.needsText) {
      children.add(const SizedBox(height: 10));
      children.add(
        TextField(
          controller: speech,
          maxLength: 240,
          minLines: 1,
          maxLines: 3,
          decoration: const InputDecoration(
            hintText: '输入你的文字发言…',
            counterText: '',
          ),
        ),
      );
    }
    if (action.phase == GamePhase.sheriffSignup) {
      children.add(const SizedBox(height: 10));
      children.add(
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'candidate', label: Text('报名上警')),
            ButtonSegment(value: 'skip', label: Text('不上警')),
          ],
          selected: {choice ?? 'candidate'},
          onSelectionChanged: (value) => onChoiceChanged(value.first),
        ),
      );
    }
    if (action.phase == GamePhase.speechOrderChoice) {
      children.add(const SizedBox(height: 10));
      children.add(
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'clockwise', label: Text('顺时针')),
            ButtonSegment(value: 'counterClockwise', label: Text('逆时针')),
          ],
          selected: {choice ?? 'clockwise'},
          onSelectionChanged: (value) => onChoiceChanged(value.first),
        ),
      );
    }
    if (action.phase == GamePhase.nightWitch) {
      children.add(const SizedBox(height: 10));
      children.add(
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('使用解药'),
              selected: choice == 'heal',
              onSelected: (_) => onChoiceChanged('heal'),
            ),
            ChoiceChip(
              label: const Text('使用毒药'),
              selected: choice == 'poison',
              onSelected: (_) => onChoiceChanged('poison'),
            ),
            ChoiceChip(
              label: const Text('不用药'),
              selected: choice == 'pass' || choice == null,
              onSelected: (_) => onChoiceChanged('pass'),
            ),
          ],
        ),
      );
    }
    final showTarget =
        action.legalTargets.isNotEmpty &&
        !(action.phase == GamePhase.nightWitch && choice != 'poison');
    if (showTarget) {
      children.add(const SizedBox(height: 10));
      children.add(
        DropdownButtonFormField<int>(
          key: ValueKey('${view.phase.name}-${action.legalTargets.join('-')}'),
          initialValue: action.legalTargets.contains(target) ? target : null,
          decoration: const InputDecoration(labelText: '选择目标'),
          items: action.legalTargets
              .map(
                (seat) => DropdownMenuItem(
                  value: seat,
                  child: Text(
                    '$seat 号 · ${view.seats.firstWhere((player) => player.seat == seat).name}',
                  ),
                ),
              )
              .toList(),
          onChanged: onTargetChanged,
        ),
      );
    }
    children.add(const SizedBox(height: 12));
    children.add(
      FilledButton.icon(
        onPressed: onSubmit,
        icon: const Icon(Icons.check_circle_outline),
        label: Text(action.phase == GamePhase.roleReveal ? '确认身份并开始' : '提交'),
      ),
    );
    return _panel(
      SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }

  Widget _panel(Widget child) => Container(
    constraints: const BoxConstraints(maxHeight: 330),
    padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
    decoration: const BoxDecoration(
      color: BoardroomColors.surface,
      border: Border(top: BorderSide(color: Color(0xFF3A3028))),
      boxShadow: [BoxShadow(color: Colors.black54, blurRadius: 16)],
    ),
    child: child,
  );
}
