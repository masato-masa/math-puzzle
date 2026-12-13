// 盤の操作（タップ・スワイプ）の検証。
//
// 盤は Canvas 上に描かれるので実機の見た目からは中身を確かめられない。
// ジェスチャーが正しく手に変換されているかは、ここで押さえておく。
//
// 実レベル（main_course.json）は生成のたびに内容が変わるので、
// ここでは固定の最小フィクスチャを使う。生成し直すたびにこのテストが
// 壊れるのを避けるため（v3_001 を直接読んでいた頃、レベル内容を
// 作り直すたびに無関係なテストまで落ちる問題が起きた）。
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:number_puzzle/game/edges.dart';
import 'package:number_puzzle/game/game_controller.dart';
import 'package:number_puzzle/game/models.dart';
import 'package:number_puzzle/widgets/puzzle_board.dart';

/// 盤の余白と盤の枠線の合計。マスの座標を出すのに使う。
/// 出口の無い辺（左・上・下）は 6、出口のある右辺だけ 44 の余白を取る。
const double _boardInset = 6.0 + 2.0;
const double _exitSideMargin = 44.0;
const double _cellSize = 100.0;

/// (1,0)の7 と (1,1)の3（左辺に −）が並ぶ 3x3 盤。上下は壁。
/// 7−3=4 で合体し、(1,2) の右から出せる。
Level _level(String _) => Level(
      levelId: 'fixture',
      title: 'fixture',
      hint: '',
      tutorial: true,
      rows: 3,
      cols: 3,
      tiles: [
        TileSpec(id: 'a', row: 1, col: 0, value: 7, edges: Edges.fromMap(null)),
        TileSpec(id: 'b', row: 1, col: 1, value: 3, edges: Edges.fromMap({'left': '−'})),
      ],
      walls: const [
        WallCell(0, 0), WallCell(0, 1), WallCell(0, 2),
        WallCell(2, 0), WallCell(2, 1), WallCell(2, 2),
      ],
      floors: const [],
      exits: const [ExitSpec(row: 1, col: 2, direction: ExitDirection.right, value: 4)],
      par: 3,
      limit: 3,
    );

/// 3×3 の盤がちょうど 1 マス 100px になる大きさで組む。
Future<void> _pumpBoard(WidgetTester tester, GameController controller) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: _cellSize * 3 + 6 + _exitSideMargin,
            height: _cellSize * 3 + 12,
            child: PuzzleBoard(controller: controller),
          ),
        ),
      ),
    ),
  );
}

/// マス (row, col) の中心の画面座標。
Offset _cellCenter(WidgetTester tester, int row, int col) {
  final origin = tester.getTopLeft(find.byType(PuzzleBoard));
  return origin +
      Offset(
        _boardInset + col * _cellSize + _cellSize / 2,
        _boardInset + row * _cellSize + _cellSize / 2,
      );
}

void main() {
  // v3_001: (1,0)の7 と (1,1)の3（左辺に −）。7−3=4 で合体する。
  testWidgets('スワイプでその向きへ動かせる', (tester) async {
    final c = GameController(_level('v3_001'));
    await _pumpBoard(tester, c);

    await tester.dragFrom(_cellCenter(tester, 1, 0), const Offset(120, 0));
    await tester.pumpAndSettle();

    expect(c.tiles.length, 1, reason: '合体して 1 枚になるはず');
    expect(c.tiles.single.value, 4, reason: '7 − 3 = 4');
    expect(c.moveCount, 1);
  });

  testWidgets('短すぎるなぞりは手にならない', (tester) async {
    final c = GameController(_level('v3_001'));
    await _pumpBoard(tester, c);

    // しきい値（マスの 35%）に満たない移動量。
    await tester.dragFrom(_cellCenter(tester, 1, 0), const Offset(20, 0));
    await tester.pumpAndSettle();

    expect(c.moveCount, 0, reason: '誤操作とみなして無視されるはず');
    expect(c.tiles.length, 2);
  });

  testWidgets('タップで選び、行き先をタップして動かせる', (tester) async {
    final c = GameController(_level('v3_001'));
    await _pumpBoard(tester, c);

    await tester.tapAt(_cellCenter(tester, 1, 0));
    await tester.pumpAndSettle();
    expect(c.selectedTileId, isNotNull, reason: 'タップで選択されるはず');

    await tester.tapAt(_cellCenter(tester, 1, 1));
    await tester.pumpAndSettle();

    expect(c.tiles.length, 1, reason: '行き先をタップして合体するはず');
    expect(c.tiles.single.value, 4);
  });

  testWidgets('動かせない向きへのスワイプは手を消費しない', (tester) async {
    final c = GameController(_level('v3_001'));
    await _pumpBoard(tester, c);

    // 上下は壁。
    await tester.dragFrom(_cellCenter(tester, 1, 0), const Offset(0, -120));
    await tester.pumpAndSettle();

    expect(c.moveCount, 0);
    expect(c.tiles.length, 2);
  });

  testWidgets('出口のマスから出口の向きへなぞると出せる', (tester) async {
    final c = GameController(_level('v3_001'));
    await _pumpBoard(tester, c);

    // 7−3=4 にしてから、(1,2) の 4 を右（出口の向き）へなぞる。
    await tester.dragFrom(_cellCenter(tester, 1, 0), const Offset(120, 0));
    await tester.pumpAndSettle();
    await tester.dragFrom(_cellCenter(tester, 1, 1), const Offset(120, 0));
    // 出口から出せる状態になると金の枠が明滅し続けるので、pumpAndSettle は使わない。
    await tester.pump(const Duration(milliseconds: 300));
    expect(c.tiles.single.col, 2, reason: '4 が出口のマスへ進むはず');
    await tester.dragFrom(_cellCenter(tester, 1, 2), const Offset(60, 0));
    await tester.pump(const Duration(milliseconds: 300));

    expect(c.tiles, isEmpty, reason: '出口から出てクリアするはず');
    expect(c.isCleared, isTrue);
    expect(c.moveCount, 3);
  });

  testWidgets('マスの端からなぞっても、指を置いたマスのタイルが動く', (tester) async {
    final c = GameController(_level('v3_001'));
    await _pumpBoard(tester, c);

    // 7 のマスの右端近く（隣の 3 との境目の手前）から右へなぞる。
    final nearEdge = _cellCenter(tester, 1, 0) + const Offset(_cellSize * 0.4, 0);
    await tester.dragFrom(nearEdge, const Offset(120, 0));
    await tester.pumpAndSettle();

    expect(c.tiles.length, 1, reason: '7 が 3 にぶつかって合体するはず');
    expect(c.tiles.single.value, 4);
  });
}
