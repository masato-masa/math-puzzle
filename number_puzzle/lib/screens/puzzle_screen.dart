import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/game_controller.dart';
import '../game/models.dart';
import '../services/progress_service.dart';
import '../services/settings_service.dart';
import '../services/sound_service.dart';
import '../theme/app_sizes.dart';
import '../theme/app_theme.dart';
import '../widgets/app_header.dart';
import '../widgets/app_sheets.dart';
import '../widgets/tool_icons.dart';
import '../widgets/clear_celebration.dart';
import '../widgets/controller_listener.dart';
import '../widgets/puzzle_board.dart';

class PuzzleScreen extends StatefulWidget {
  const PuzzleScreen({
    super.key,
    required this.level,
    required this.soundService,
    required this.progressService,
    required this.settingsService,
    this.onNextLevel,
    this.stageNumber,
  });

  final Level level;
  final SoundService soundService;
  final ProgressService progressService;
  final SettingsService settingsService;
  final VoidCallback? onNextLevel;

  /// コースの中で何面目か（1 から）。見出しに出す。最初の面では遊び方を 1 回だけ開く。
  final int? stageNumber;

  @override
  State<PuzzleScreen> createState() => _PuzzleScreenState();
}

class _PuzzleScreenState extends State<PuzzleScreen> {
  late GameController _controller;
  bool _dialogShown = false;

  /// クリア演出を出している間 true。演出が終わってから結果を出す。
  bool _celebrating = false;

  @override
  void initState() {
    super.initState();
    _controller = GameController(widget.level)..onSound = widget.soundService.playEvent;
    _controller.addListener(_onControllerChanged);
    // はじめて遊ぶ人には、最初の面で遊び方を 1 回だけ見せる。
    if (widget.stageNumber == 1 && !widget.settingsService.helpSeen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        widget.settingsService.markHelpSeen();
        showHelpSheet(context);
      });
    }
  }

  @override
  void dispose() {
    _controller.removeListener(_onControllerChanged);
    _controller.dispose();
    super.dispose();
  }

  void _onControllerChanged() {
    if (_dialogShown) return;
    if (_controller.isCleared) {
      _dialogShown = true;
      widget.progressService.recordClear(
        widget.level.levelId,
        _controller.moveCount,
        perfect: _controller.isPerfectClear,
      );
      // 演出を挟んでから結果を出す（[_onCelebrationFinished] で続く）。
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => _celebrating = true);
      });
    } else if (_controller.isFailed) {
      _dialogShown = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showFailDialog());
    }
  }

  void _onCelebrationFinished() {
    if (!mounted) return;
    setState(() => _celebrating = false);
    _showClearDialog();
  }

  void _restart() {
    setState(() {
      _dialogShown = false;
      _celebrating = false;
      _controller.restart();
    });
  }

  void _undoAndClearDialog() {
    setState(() {
      _dialogShown = false;
      _celebrating = false;
      _controller.undo();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Column(
                children: [
                  // 行 1 はナビゲーションだけ。残り手数は行 2（ステータスバー）へ。
                  ControllerListener(
                    controller: _controller,
                    builder: (context) {
                      final left = _controller.movesLeft;
                      final n = widget.stageNumber;
                      return AppHeader(
                        title: n == null ? widget.level.title : '$n. ${widget.level.title}',
                        onBack: () => Navigator.of(context).pop(),
                        onSettings: () => showSettingsSheet(
                          context,
                          settings: widget.settingsService,
                          onSfxChanged: (v) {
                            widget.settingsService.setSfxEnabled(v);
                            widget.soundService.sfxEnabled = v;
                            setState(() {});
                          },
                        ),
                        onHelp: () => showHelpSheet(context),
                        status: [
                          StatPill(
                            label: 'のこり',
                            value: '$left',
                            // 上限は最短手数ちょうどなので「残りわずか」は常の状態。
                            // 赤くするのは使い切ったときだけにする。
                            valueColor: left <= 0 ? AppColors.warn : null,
                            trailing: '/ ${widget.level.limit}手',
                          ),
                        ],
                      );
                    },
                  ),
                  // 説明文はチュートリアルの面だけ。ほかの面でも同じ高さを取り、
                  // 盤の位置が面ごとに動かないようにする。
                  SizedBox(
                    height: 46,
                    child: Center(
                      child: widget.level.hint.isNotEmpty && widget.level.tutorial
                          ? Text(
                              widget.level.hint,
                              style: AppTextStyles.body.copyWith(fontSize: 14, height: 1.5),
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            )
                          : null,
                    ),
                  ),
                  Expanded(
                    child: Center(
                      child: PuzzleBoard(controller: _controller),
                    ),
                  ),
                  SizedBox(
                    height: 24,
                    child: _MessageLine(controller: _controller),
                  ),
                  // 操作のボタンは盤面の下。上＝ナビゲーション、下＝操作で
                  // どのゲームも同じ形にしてある。
                  Padding(
                    padding: const EdgeInsets.only(top: 8, bottom: 4),
                    child: _ToolRowForGame(
                      controller: _controller,
                      // クリアの演出中に「もどす」を押すと、記録だけ残って
                      // 盤が戻るので、演出が終わるまで押せなくする。
                      locked: _celebrating || _controller.isCleared,
                      onUndo: () {
                        setState(() => _dialogShown = false);
                        _controller.undo();
                      },
                      onReset: _restart,
                      onHint: () => setState(() => _controller.peekHint()),
                    ),
                  ),
                ],
              ),
            ),
            if (_celebrating)
              Positioned.fill(
                child: ClearCelebration(onFinished: _onCelebrationFinished),
              ),
          ],
        ),
      ),
    );
  }

  /// ダイアログのボタンは指で押せる高さ（共通 UI の hit）以上にする。
  static final ButtonStyle _dialogButton = ButtonStyle(
    minimumSize: WidgetStatePropertyAll(Size(88, AppSizes.hit + 4)),
  );

  Future<void> _showClearDialog() async {
    // 成功の手ごたえ（ネイティブ版。web では何も起きない）
    HapticFeedback.mediumImpact();
    final moves = _controller.moveCount;
    final par = widget.level.par;
    final perfect = _controller.isPerfectClear;
    final hasNext = widget.onNextLevel != null;
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => Dialog(
        backgroundColor: AppColors.surface,
        insetPadding: const EdgeInsets.all(28),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: const BorderSide(color: AppColors.gold, width: 1.4),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 26, 24, 18),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'クリア！',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.display.copyWith(
                    color: AppColors.gold,
                    fontSize: 28,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  moves <= par ? '最短の $moves 手で解けました。' : '$moves 手で解けました（最短は $par 手）。',
                  textAlign: TextAlign.center,
                  style: AppTextStyles.body,
                ),
                if (perfect) ...[
                  const SizedBox(height: 6),
                  Text(
                    '✨ ヒントも「もどす」も使わずにクリア',
                    textAlign: TextAlign.center,
                    style: AppTextStyles.body.copyWith(
                      color: AppColors.gold,
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                if (hasNext)
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      minimumSize: Size.fromHeight(AppSizes.hit + 4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
                    ),
                    onPressed: () {
                      Navigator.of(context).pop();
                      Navigator.of(context).pop();
                      widget.onNextLevel!();
                    },
                    child: const Text('次のステージへ'),
                  ),
                const SizedBox(height: 6),
                TextButton(
                  style: _dialogButton,
                  onPressed: () {
                    Navigator.of(context).pop();
                    Navigator.of(context).pop();
                  },
                  child: const Text('もどる'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showFailDialog() async {
    // 失敗は重めに 1 回
    HapticFeedback.heavyImpact();
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.warn, width: 1.2),
        ),
        title: const Text('手数オーバー', style: TextStyle(color: AppColors.warn, fontWeight: FontWeight.w700)),
        content: Text('${widget.level.limit} 手以内にタイルを出し切れませんでした', style: AppTextStyles.body),
        actions: [
          TextButton(
            style: _dialogButton,
            onPressed: () {
              Navigator.of(context).pop();
              _undoAndClearDialog();
            },
            child: const Text('1手戻す'),
          ),
          ElevatedButton(
            style: _dialogButton,
            onPressed: () {
              Navigator.of(context).pop();
              _restart();
            },
            child: const Text('やり直す'),
          ),
        ],
      ),
    );
  }
}

/// 盤面の下のツール行。ヒントは 1 手目にしか出せないので、
/// 出せないときは押せない見た目にする（隠すと位置が動いてしまう）。
class _ToolRowForGame extends StatelessWidget {
  const _ToolRowForGame({
    required this.controller,
    required this.onUndo,
    required this.onReset,
    required this.onHint,
    this.locked = false,
  });

  final GameController controller;
  final bool locked;
  final VoidCallback onUndo;
  final VoidCallback onReset;
  final VoidCallback onHint;

  @override
  Widget build(BuildContext context) {
    return ControllerListener(
      controller: controller,
      builder: (context) {
        // ヒントは最初の一手にしか対応していないので、1手目でしか出せない。
        final hintAvailable = controller.level.hintMove != null &&
            controller.moveCount == 0 &&
            !controller.isCleared &&
            !controller.isFailed &&
            !locked;
        return ToolRow(
          children: [
            ToolButton(
              kind: ToolIconKind.undo,
              tooltip: 'もどす',
              onPressed: controller.canUndo && !locked ? onUndo : null,
            ),
            ToolButton(
              kind: ToolIconKind.reset,
              tooltip: 'やり直す',
              onPressed: onReset,
            ),
            if (controller.level.hintMove != null)
              ToolButton(
                kind: ToolIconKind.hint,
                tooltip: controller.moveCount == 0 ? 'ヒント' : 'ヒントは1手目だけ使えます',
                onPressed: hintAvailable ? onHint : null,
              ),
          ],
        );
      },
    );
  }
}

/// 盤の下の一言（動けなかった理由など）。読める間だけ出して、
/// 2.5 秒で薄くして消す。赤ではなく本文の色で、責める調子にしない。
class _MessageLine extends StatefulWidget {
  const _MessageLine({required this.controller});

  final GameController controller;

  @override
  State<_MessageLine> createState() => _MessageLineState();
}

class _MessageLineState extends State<_MessageLine> {
  String _text = '';
  bool _visible = false;
  Timer? _timer;
  String? _last;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onChanged);
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.controller.removeListener(_onChanged);
    super.dispose();
  }

  void _onChanged() {
    final m = widget.controller.message;
    if (m == _last) return;
    _last = m;
    _timer?.cancel();
    if (m == null || m.isEmpty) {
      setState(() => _visible = false);
      return;
    }
    setState(() {
      _text = m;
      _visible = true;
    });
    _timer = Timer(const Duration(milliseconds: 2500), () {
      if (mounted) setState(() => _visible = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      opacity: _visible ? 1 : 0,
      duration: const Duration(milliseconds: 250),
      child: Text(
        _text,
        style: AppTextStyles.body.copyWith(fontSize: 14, height: 1.4),
        textAlign: TextAlign.center,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}
