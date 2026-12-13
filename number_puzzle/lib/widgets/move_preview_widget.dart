import 'package:flutter/material.dart';

import '../game/direction.dart';
import '../theme/app_theme.dart';

/// 選択中のタイルが「その向きへ動いたらどうなるか」を盤の上に重ねて見せる。
///
/// ルールの中核（接する 2 辺のうち片方だけに演算子があるときだけ合体できる）は
/// 盤を見ただけでは読み取りにくく、試して初めて分かる状態だった。
/// 動かせる先・合体できる先をあらかじめ出すことで、
/// 「手を無駄にしないと確かめられない」状況を無くすのがねらい。
///
/// 計算後の値は出さない。数字を出すと「タイル本来の数字」なのか
/// 「計算した後の数字」なのか一見して区別がつかず、しかも床の色
/// （床の発光色は floor_cell_widget.dart 参照）と重なって見づらかった。
/// 計算自体は暗算できる範囲、あるいは実際に動かして確かめられる範囲に
/// とどめてあるので、先出しの数字が無くても支障は無い。
///
/// 出すのは移動先マスの枠と向きの矢印だけ。合体できる相手には何も
/// 重ねない（相手のマスにはタイルが載っているので、枠を重ねると
/// 数字が隠れるうえ、印の形によっては「そこへは行けない」という
/// 逆の意味に見えてしまう）。
class MoveDestinationMarker extends StatelessWidget {
  const MoveDestinationMarker({
    super.key,
    required this.cellSize,
    required this.direction,
  });

  final double cellSize;
  final Direction direction;

  @override
  Widget build(BuildContext context) {
    final inset = cellSize * 0.16;
    return IgnorePointer(
      child: Padding(
        padding: EdgeInsets.all(inset),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(cellSize * 0.12),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: 0.55),
              width: 1.6,
            ),
            color: AppColors.gold.withValues(alpha: 0.07),
          ),
          alignment: Alignment.center,
          child: Icon(
            _arrowFor(direction),
            size: cellSize * 0.26,
            color: AppColors.gold.withValues(alpha: 0.75),
          ),
        ),
      ),
    );
  }

  IconData _arrowFor(Direction d) => switch (d) {
        Direction.up => Icons.keyboard_arrow_up,
        Direction.down => Icons.keyboard_arrow_down,
        Direction.left => Icons.keyboard_arrow_left,
        Direction.right => Icons.keyboard_arrow_right,
      };
}

/// ヒントで示された向きだけを、他の行き先プレビューと区別する飾り。
/// 中身（矢印や合体マーク）はそのまま、周りに脈打つ光の輪を足す。
class HintGlow extends StatefulWidget {
  const HintGlow({super.key, required this.cellSize, required this.child});

  final double cellSize;
  final Widget child;

  @override
  State<HintGlow> createState() => _HintGlowState();
}

class _HintGlowState extends State<HintGlow> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final t = _controller.value; // 0 -> 1 -> 0
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: widget.cellSize * (0.7 + 0.16 * t),
                height: widget.cellSize * (0.7 + 0.16 * t),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: AppColors.gold.withValues(alpha: 0.8 - 0.5 * t),
                    width: 2,
                  ),
                ),
              ),
              child!,
            ],
          );
        },
        child: widget.child,
      ),
    );
  }
}


/// 選択中のタイルがぶつかって合体できる（または炎で燃やせる）相手の印。
/// マスの四隅に金の角かっこだけを描く。相手の数字と演算子は隠さない。
class MergeTargetMarker extends StatelessWidget {
  const MergeTargetMarker({super.key, required this.cellSize});

  final double cellSize;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: CustomPaint(
        size: Size.square(cellSize),
        painter: _CornerBracketPainter(
          color: AppColors.gold.withValues(alpha: 0.9),
          strokeWidth: cellSize < 50 ? 2.0 : 2.6,
        ),
      ),
    );
  }
}

class _CornerBracketPainter extends CustomPainter {
  _CornerBracketPainter({required this.color, required this.strokeWidth});

  final Color color;
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final inset = strokeWidth;
    final len = size.shortestSide * 0.22;
    final l = inset, t = inset;
    final r = size.width - inset, b = size.height - inset;
    final path = Path()
      ..moveTo(l, t + len)
      ..lineTo(l, t)
      ..lineTo(l + len, t)
      ..moveTo(r - len, t)
      ..lineTo(r, t)
      ..lineTo(r, t + len)
      ..moveTo(r, b - len)
      ..lineTo(r, b)
      ..lineTo(r - len, b)
      ..moveTo(l + len, b)
      ..lineTo(l, b)
      ..lineTo(l, b - len);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(_CornerBracketPainter old) =>
      old.color != color || old.strokeWidth != strokeWidth;
}

/// 出口から出せる状態のタイルを囲む、ゆっくり明滅する金の枠。
/// 「あとは札を押す（または出口へなぞる）だけ」と伝える。
class ExitReadyFrame extends StatefulWidget {
  const ExitReadyFrame({super.key, required this.cellSize});

  final double cellSize;

  @override
  State<ExitReadyFrame> createState() => _ExitReadyFrameState();
}

class _ExitReadyFrameState extends State<ExitReadyFrame>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final radius = widget.cellSize * 0.16;
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;
          return Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              border: Border.all(
                color: AppColors.gold.withValues(alpha: 0.55 + 0.4 * t),
                width: 2.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.gold.withValues(alpha: 0.18 + 0.25 * t),
                  blurRadius: 10,
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}
