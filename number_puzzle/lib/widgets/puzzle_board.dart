import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../game/direction.dart';
import '../game/edges.dart';
import '../game/floor.dart';
import '../game/game_controller.dart';
import '../game/models.dart';
import '../game/move_event.dart';
import '../game/tile_state.dart';
import '../theme/app_theme.dart';
import 'controller_listener.dart';
import 'exit_marker_widget.dart';
import 'floor_cell_widget.dart';
import 'move_preview_widget.dart';
import 'tile_widget.dart';

const _kMoveAnim = Duration(milliseconds: 170);
const _kGhostAnim = Duration(milliseconds: 220);
const _kExitMargin = 44.0;

/// 出口の無い辺に残す最小の余白（盤の影が切れない程度）。
const _kSideGap = 6.0;

/// 盤の四辺の余白。出口のある辺だけ札の分を取り、無い辺は詰めて
/// そのぶん盤（マス）を大きくする。
class _Margins {
  final double left, top, right, bottom;
  const _Margins(this.left, this.top, this.right, this.bottom);

  factory _Margins.of(Level level) {
    double side(ExitDirection d) {
      final exits = level.exits.where((e) => e.direction == d).toList();
      if (exits.isEmpty) return _kSideGap;
      if (d == ExitDirection.left || d == ExitDirection.right) {
        // 左右の札は横幅が余白に収まらないといけないので、
        // 「15〜16」のような長い札があるときだけ少し広げる。
        var longest = 0;
        for (final e in exits) {
          if (e.label.length > longest) longest = e.label.length;
        }
        return _kExitMargin + (longest - 2).clamp(0, 4).toDouble() * 8.0;
      }
      return _kExitMargin;
    }

    return _Margins(
      side(ExitDirection.left),
      side(ExitDirection.up),
      side(ExitDirection.right),
      side(ExitDirection.down),
    );
  }
}

/// 選択中タイルの行き先 1 件分（表示用にほぐしたもの）。
class _Preview {
  final Direction direction;
  final int row, col;
  final bool isMerge;
  final bool isHint;
  const _Preview({
    required this.direction,
    required this.row,
    required this.col,
    required this.isMerge,
    this.isHint = false,
  });
}

class _GhostSpec {
  final int fromRow, fromCol, toRow, toCol, value;
  _GhostSpec({
    required this.fromRow,
    required this.fromCol,
    required this.toRow,
    required this.toCol,
    required this.value,
  });
}

/// 氷スライドの通過マスに一瞬だけ出す軌跡の粒 1 個ぶん。
///
/// 氷は「当たるまで止まらない」ので 1 手で何マスも進むが、タイル本体は
/// AnimatedPositioned で始点から終点へ直接すべるだけなので、途中の
/// マスを本当に通ったのかが伝わりにくい（特に距離が長いとき）。
/// 通過マスに軌跡を灯すことで、物理的に滑った感触を補う。
class _TrailDotSpec {
  final int row, col;
  final int index; // 出現を少しずつ遅らせるための順番
  _TrailDotSpec({required this.row, required this.col, required this.index});
}

/// 盤面の描画とタップ操作。ゲームルールの判定は一切持たず、
/// GameController を呼ぶだけ（このクラスの責務は「見た目とジェスチャー」）。
class PuzzleBoard extends StatefulWidget {
  const PuzzleBoard({super.key, required this.controller});

  final GameController controller;

  @override
  State<PuzzleBoard> createState() => _PuzzleBoardState();
}

class _PuzzleBoardState extends State<PuzzleBoard> {
  final List<_GhostSpec> _ghosts = [];
  final List<_TrailDotSpec> _trail = [];

  // 動けなかったタイルを小さく揺らすための印（tick が変わるたびに 1 回揺れる）。
  String? _shakeTileId;
  int _shakeTick = 0;

  // スワイプ操作の途中経過（なぞり始めた位置・マスと、最後の指の位置）
  Offset? _panStart;
  Offset _panLast = Offset.zero;
  (int, int)? _panFrom;

  Direction? _directionTo(TileState from, int row, int col) {
    final dr = row - from.row, dc = col - from.col;
    if (dr == 0 && dc == 0) return null;
    if (dr == 0) return dc > 0 ? Direction.right : Direction.left;
    if (dc == 0) return dr > 0 ? Direction.down : Direction.up;
    return null; // 同じ行・列でなければ向きを決められない
  }

  /// 盤の左上を原点とした座標を、マスの位置に直す。盤の外なら null。
  (int, int)? _cellAt(Offset pos, double cellSize) {
    final level = widget.controller.level;
    final col = (pos.dx / cellSize).floor();
    final row = (pos.dy / cellSize).floor();
    if (row < 0 || row >= level.rows || col < 0 || col >= level.cols) return null;
    return (row, col);
  }

  void _onBoardTap(Offset pos, double cellSize) {
    final cell = _cellAt(pos, cellSize);
    if (cell != null) _onCellTap(cell.$1, cell.$2);
  }

  void _onPanStart(Offset pos, double cellSize) {
    _panStart = pos;
    _panLast = pos;
    _panFrom = _cellAt(pos, cellSize);
  }

  /// スワイプで直接動かす。なぞり始めたマスのタイルを、
  /// 指を動かした向き（縦横のうち移動量が大きい方）へ 1 手動かす。
  ///
  /// タップ 2 回（選ぶ→行き先）でも動かせるが、
  /// 「そのタイルをその向きへ」という操作はスワイプの方が直接的なので、
  /// 両方を受け付けるようにしてある。
  void _onPanEnd(double cellSize) {
    final from = _panFrom;
    final start = _panStart;
    _panFrom = null;
    _panStart = null;
    if (from == null || start == null) return;

    final c = widget.controller;
    if (c.isCleared || c.isFailed) return;

    final delta = _panLast - start;
    // 短すぎるなぞりは誤操作とみなす（タップとの取り違えを防ぐ）。
    if (delta.distance < cellSize * 0.35) return;

    final dir = delta.dx.abs() > delta.dy.abs()
        ? (delta.dx > 0 ? Direction.right : Direction.left)
        : (delta.dy > 0 ? Direction.down : Direction.up);

    final tile = c.tileAt(from.$1, from.$2);
    if (tile == null) return;

    // 出口のマスから出口の向きへなぞったら、出口の札を押したのと同じにする。
    // （盤の外へは動けないので、普通の移動としては必ず止められる向き）
    for (final exit in c.level.exits) {
      if (exit.row == from.$1 &&
          exit.col == from.$2 &&
          exit.direction.name == dir.name) {
        c.selectTile(tile.id);
        _onExitTap(exit);
        return;
      }
    }

    c.selectTile(tile.id);
    _performMove(tile, dir);
  }

  void _onCellTap(int row, int col) {
    final c = widget.controller;
    if (c.isCleared || c.isFailed) return;

    final tapped = c.tileAt(row, col);
    final selectedId = c.selectedTileId;

    if (selectedId == null) {
      if (tapped != null) c.selectTile(tapped.id);
      return;
    }
    if (tapped != null && tapped.id == selectedId) {
      c.selectTile(null);
      return;
    }
    final selected = c.tileById(selectedId);
    if (selected == null) {
      c.selectTile(null);
      return;
    }

    final dir = _directionTo(selected, row, col);
    if (tapped != null) {
      // 別のタイルを押したとき。選択中タイルがその向きへ動いて
      // ぶつかる相手がそのタイルなら動かす（合体・燃やす、または
      // すぐ隣で計算できない理由を見せる）。それ以外は選び直す。
      if (dir != null) {
        final res = c.previewMove(selected.id, dir);
        final adjacent = (row - selected.row).abs() + (col - selected.col).abs() == 1;
        final hitsTapped = !res.isBlocked && res.target?.id == tapped.id;
        if (hitsTapped || (res.isBlocked && adjacent)) {
          _performMove(selected, dir);
          return;
        }
      }
      c.selectTile(tapped.id);
      return;
    }
    if (dir != null) _performMove(selected, dir);
  }

  void _performMove(TileState tile, Direction dir) {
    final origValue = tile.value;
    final event = widget.controller.attemptMove(tile.id, dir);
    if (event.kind == MoveEventKind.blocked) {
      // 動けなかったことを、文字だけでなく手ざわりでも伝える。
      HapticFeedback.lightImpact();
      setState(() {
        _shakeTileId = tile.id;
        _shakeTick++;
      });
      return;
    }
    if (event.kind == MoveEventKind.merged || event.kind == MoveEventKind.burned) {
      HapticFeedback.selectionClick();
    }
    if (event.kind == MoveEventKind.merged) {
      _spawnGhost(
        fromRow: event.fromRow,
        fromCol: event.fromCol,
        toRow: event.toRow,
        toCol: event.toCol,
        value: origValue,
      );
    } else if (event.kind == MoveEventKind.moved) {
      // 素の移動で 2 マス以上動くのは氷スライドしかありえない
      // （氷が無ければ 1 手は必ず 1 マスで止まる）。
      final dr = event.toRow - event.fromRow;
      final dc = event.toCol - event.fromCol;
      final dist = dr.abs() + dc.abs();
      if (dist > 1) {
        _spawnTrail(event.fromRow, event.fromCol, event.toRow, event.toCol);
      }
    }
  }

  void _spawnTrail(int fromRow, int fromCol, int toRow, int toCol) {
    final dr = (toRow - fromRow).sign;
    final dc = (toCol - fromCol).sign;
    final dist = (toRow - fromRow).abs() + (toCol - fromCol).abs();
    final dots = <_TrailDotSpec>[
      for (var i = 1; i < dist; i++)
        _TrailDotSpec(row: fromRow + dr * i, col: fromCol + dc * i, index: i),
    ];
    setState(() => _trail.addAll(dots));
    Future.delayed(const Duration(milliseconds: 380), () {
      if (!mounted) return;
      setState(() => _trail.removeWhere(dots.contains));
    });
  }

  void _spawnGhost({
    required int fromRow,
    required int fromCol,
    required int toRow,
    required int toCol,
    required int value,
  }) {
    final ghost = _GhostSpec(
      fromRow: fromRow,
      fromCol: fromCol,
      toRow: toRow,
      toCol: toCol,
      value: value,
    );
    setState(() => _ghosts.add(ghost));
    Future.delayed(_kGhostAnim, () {
      if (!mounted) return;
      setState(() => _ghosts.remove(ghost));
    });
  }

  void _onExitTap(ExitSpec exit) {
    final event = widget.controller.attemptExit(exit);
    if (event != null) HapticFeedback.selectionClick();
  }

  /// 選択中のタイルについて、4 方向それぞれの行き先を調べる。
  /// 動かせない向きは省く（盤上には「できること」だけを出す）。
  List<_Preview> _previews() {
    final c = widget.controller;
    final id = c.selectedTileId;
    if (id == null || c.isCleared || c.isFailed) return const [];
    final tile = c.tileById(id);
    if (tile == null) return const [];

    final out = <_Preview>[];
    for (final d in kAllDirections) {
      final res = c.previewMove(id, d);
      if (res.isBlocked) continue;
      out.add(_Preview(
        direction: d,
        row: res.toRow,
        col: res.toCol,
        isMerge: res.isMerge || res.kind == MoveEventKind.burned,
        // ヒントで示されたタイルの、示された向きだけを区別する。
        isHint: c.hintTileId == id && c.hintDirection == d,
      ));
    }
    return out;
  }

  Widget _positionedPreview(_Preview p, double cellSize) {
    // 合体できる相手には、マスの四隅にだけ金の角かっこを出す。
    // 数字や演算子を隠さず、✕ のような「行けない」に見える印も使わない。
    // ヒントで示された向きのときだけ、光の輪を足す。
    final marker = p.isMerge
        ? MergeTargetMarker(cellSize: cellSize)
        : MoveDestinationMarker(cellSize: cellSize, direction: p.direction);
    return Positioned(
      left: p.col * cellSize,
      top: p.row * cellSize,
      width: cellSize,
      height: cellSize,
      child: p.isHint ? HintGlow(cellSize: cellSize, child: marker) : marker,
    );
  }

  /// 通れるマスがすべて氷か。氷は「装置」ではなく「地形」なので、
  /// 盤一面が氷のときにマスごとの印を出すと画面が記号で埋まってしまう。
  /// その場合は印をやめ、盤そのものを氷の色にして「ここは全部氷」と
  /// 一目で分かる見せ方に切り替える。
  bool get _isIceField {
    final level = widget.controller.level;
    var open = 0;
    for (var r = 0; r < level.rows; r++) {
      for (var c = 0; c < level.cols; c++) {
        if (level.isWall(r, c)) continue;
        open++;
        if (level.floorAt(r, c)?.kind != FloorKind.ice) return false;
      }
    }
    return open > 0;
  }

  @override
  Widget build(BuildContext context) {
    final level = widget.controller.level;
    final iceField = _isIceField;

    return ControllerListener(
      controller: widget.controller,
      builder: (context) {
        final m = _Margins.of(level);
        return LayoutBuilder(
          builder: (context, constraints) {
            final availW = constraints.maxWidth - m.left - m.right;
            final availH = constraints.maxHeight - m.top - m.bottom;
            final cellFromW = availW / level.cols;
            final cellFromH = availH / level.rows;
            final cellSize = (cellFromW < cellFromH ? cellFromW : cellFromH)
                .clamp(24.0, 140.0);
            final boardW = cellSize * level.cols;
            final boardH = cellSize * level.rows;

            return SizedBox(
              width: boardW + m.left + m.right,
              height: boardH + m.top + m.bottom,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: m.left,
                    top: m.top,
                    width: boardW,
                    height: boardH,
                    child: Container(
                      decoration: BoxDecoration(
                        // 全面氷の盤は、マスごとの印ではなく盤の色で示す。
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: iceField
                              ? [
                                  Color.lerp(AppColors.groundTop,
                                      AppColors.cyan, 0.22)!,
                                  Color.lerp(AppColors.ground,
                                      AppColors.cyan, 0.14)!,
                                ]
                              : const [AppColors.groundTop, AppColors.ground],
                          stops: const [0.0, 0.55],
                        ),
                        border: Border.all(
                          color: iceField
                              ? AppColors.cyan.withValues(alpha: 0.55)
                              : AppColors.rule,
                          width: 2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.55),
                            blurRadius: 18,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      // タップとスワイプを盤全体で 1 か所に受ける。
                      // マスごとに検出器を置くと、スワイプが最初のマスで
                      // 途切れてしまうため。
                      child: GestureDetector(
                        behavior: HitTestBehavior.opaque,
                        // なぞり始めの位置を「指を置いた位置」にする。既定の
                        // start だと少し動いた後の位置になり、マスの端から
                        // なぞると隣のマスのタイルを動かしてしまう。
                        dragStartBehavior: DragStartBehavior.down,
                        onTapUp: (d) => _onBoardTap(d.localPosition, cellSize),
                        onPanStart: (d) => _onPanStart(d.localPosition, cellSize),
                        onPanUpdate: (d) => _panLast = d.localPosition,
                        onPanEnd: (_) => _onPanEnd(cellSize),
                        child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          for (var r = 0; r < level.rows; r++)
                            for (var c = 0; c < level.cols; c++)
                              Positioned(
                                left: c * cellSize,
                                top: r * cellSize,
                                width: cellSize,
                                height: cellSize,
                                child: IgnorePointer(
                                  child: Container(
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: Colors.white.withValues(alpha: 0.05),
                                        width: 0.6,
                                      ),
                                    ),
                                    child: FloorCellWidget(
                                      cellSize: cellSize,
                                      isWall: level.isWall(r, c),
                                      floor: level.floorAt(r, c)?.kind,
                                      usesLeft: level.floorAt(r, c) == null
                                          ? null
                                          : widget.controller.floorUsesLeft(r, c),
                                      suppressIce: iceField,
                                    ),
                                  ),
                                ),
                              ),
                          for (final dot in _trail)
                            _SlideTrailDot(
                              key: ValueKey('trail_${dot.row}_${dot.col}_${dot.index}'),
                              row: dot.row,
                              col: dot.col,
                              delay: Duration(milliseconds: dot.index * 22),
                              cellSize: cellSize,
                            ),
                          for (final t in widget.controller.tiles)
                            AnimatedPositioned(
                              key: ValueKey(t.id),
                              duration: _kMoveAnim,
                              curve: Curves.easeOutCubic,
                              left: t.col * cellSize,
                              top: t.row * cellSize,
                              width: cellSize,
                              height: cellSize,
                              child: IgnorePointer(
                                child: _Shake(
                                  tick: _shakeTileId == t.id ? _shakeTick : 0,
                                  child: TileWidget(
                                    value: t.value,
                                    edges: t.edges,
                                    fixed: t.fixed,
                                    selected: widget.controller.selectedTileId == t.id,
                                    cellSize: cellSize,
                                  ),
                                ),
                              ),
                            ),
                          // 出口から出せる状態のタイルを金の枠で囲む（札と同じ色）。
                          for (final exit in level.exits)
                            if (_exitReady(exit))
                              Positioned(
                                key: ValueKey('ready_${exit.row}_${exit.col}'),
                                left: exit.col * cellSize,
                                top: exit.row * cellSize,
                                width: cellSize,
                                height: cellSize,
                                child: ExitReadyFrame(cellSize: cellSize),
                              ),
                          // 選択中タイルの行き先プレビュー。タイルより上に重ねる。
                          for (final p in _previews()) _positionedPreview(p, cellSize),
                          for (final g in _ghosts)
                            _FlyingGhost(key: ObjectKey(g), ghost: g, cellSize: cellSize),
                        ],
                      ),
                      ),
                    ),
                  ),
                  for (final exit in level.exits)
                    _positionedExit(exit, cellSize, boardW, boardH, m),
                ],
              ),
            );
          },
        );
      },
    );
  }

  bool _exitReady(ExitSpec exit) {
    final c = widget.controller;
    if (c.isCleared || c.isFailed) return false;
    final tile = c.tileAt(exit.row, exit.col);
    return tile != null && exit.accepts(tile.value);
  }

  Widget _positionedExit(
      ExitSpec exit, double cellSize, double boardW, double boardH, _Margins m) {
    // 出口のタップ範囲は、その辺の余白いっぱい（盤の外側の SizedBox の中）に取る。
    // はみ出すとそこは押しても反応しないため。札はその中で 1 行に収める。
    final cx = m.left + exit.col * cellSize + cellSize / 2;
    final cy = m.top + exit.row * cellSize + cellSize / 2;
    final across = cellSize < 72.0 ? cellSize : 72.0; // 札の並ぶ向きの幅
    double left, top, w, h;
    switch (exit.direction) {
      case ExitDirection.up:
        w = across;
        h = m.top - 4;
        left = cx - w / 2;
        top = 2;
      case ExitDirection.down:
        w = across;
        h = m.bottom - 4;
        left = cx - w / 2;
        top = m.top + boardH + 2;
      case ExitDirection.left:
        w = m.left - 4;
        h = across;
        left = 2;
        top = cy - h / 2;
      case ExitDirection.right:
        w = m.right - 4;
        h = across;
        left = m.left + boardW + 2;
        top = cy - h / 2;
    }

    void onTap() => _onExitTap(exit);

    return Positioned(
      left: left,
      top: top,
      width: w,
      height: h,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Center(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: ExitMarkerWidget(
              exit: exit,
              ready: _exitReady(exit),
              onTap: onTap,
            ),
          ),
        ),
      ),
    );
  }
}

/// 合体アニメーション用のゴースト。mover が消えた瞬間から短時間だけ、
/// target の位置へ滑り込むように見せる（実データは既に更新済みで、
/// これは視覚効果のみ）。
/// 氷スライドの通過マスに一瞬灯る光の粒。[delay] だけ遅れて現れ、
/// 手前のマスから奥のマスへ順に灯っていくことで「通り過ぎた」向きが
/// 伝わるようにしてある。
class _SlideTrailDot extends StatefulWidget {
  const _SlideTrailDot({
    super.key,
    required this.row,
    required this.col,
    required this.delay,
    required this.cellSize,
  });

  final int row, col;
  final Duration delay;
  final double cellSize;

  @override
  State<_SlideTrailDot> createState() => _SlideTrailDotState();
}

class _SlideTrailDotState extends State<_SlideTrailDot> {
  bool _visible = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(widget.delay, () {
      if (mounted) setState(() => _visible = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.cellSize;
    return Positioned(
      left: widget.col * size,
      top: widget.row * size,
      width: size,
      height: size,
      child: IgnorePointer(
        child: AnimatedOpacity(
          opacity: _visible ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 90),
          curve: Curves.easeOut,
          child: Center(
            child: Container(
              width: size * 0.22,
              height: size * 0.22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.cyan.withValues(alpha: 0.75),
                boxShadow: [
                  BoxShadow(color: AppColors.cyan.withValues(alpha: 0.6), blurRadius: 6),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FlyingGhost extends StatefulWidget {
  const _FlyingGhost({super.key, required this.ghost, required this.cellSize});
  final _GhostSpec ghost;
  final double cellSize;

  @override
  State<_FlyingGhost> createState() => _FlyingGhostState();
}

class _FlyingGhostState extends State<_FlyingGhost> {
  bool _atDestination = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      setState(() => _atDestination = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final g = widget.ghost;
    final row = _atDestination ? g.toRow : g.fromRow;
    final col = _atDestination ? g.toCol : g.fromCol;
    return AnimatedPositioned(
      duration: _kGhostAnim,
      curve: Curves.easeIn,
      left: col * widget.cellSize,
      top: row * widget.cellSize,
      width: widget.cellSize,
      height: widget.cellSize,
      child: AnimatedOpacity(
        duration: _kGhostAnim,
        opacity: _atDestination ? 0.0 : 1.0,
        curve: Curves.easeIn,
        child: IgnorePointer(
          child: TileWidget(
            value: g.value,
            edges: Edges.empty(),
            fixed: false,
            selected: false,
            cellSize: widget.cellSize,
          ),
        ),
      ),
    );
  }
}

/// [tick] が 0 以外の値に変わるたびに、子を左右に小さく 1 回揺らす。
/// 「そこへは動けない」を、手数を使わずに伝えるための反応。
class _Shake extends StatefulWidget {
  const _Shake({required this.tick, required this.child});

  final int tick;
  final Widget child;

  @override
  State<_Shake> createState() => _ShakeState();
}

class _ShakeState extends State<_Shake> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );

  @override
  void didUpdateWidget(_Shake old) {
    super.didUpdateWidget(old);
    if (widget.tick != 0 && widget.tick != old.tick) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        final dx = math.sin(t * math.pi * 4) * 5 * (1 - t);
        return Transform.translate(offset: Offset(dx, 0), child: child);
      },
      child: widget.child,
    );
  }
}
