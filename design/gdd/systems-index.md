# 数式パズル — 仕組みの一覧（systems index）

> **実装から書き起こした一覧** — 2026-12-13、コミット 376ff07 の時点のコードから作った。状態はコードの有無で付けたもので、持ち主が設計として承認したものではない。

| # | 仕組み | 層 | 状態 | 設計文書 | 実装のありか |
|---|--------|----|------|----------|--------------|
| 1 | 盤・壁・タイル（固定タイルを含む） | 土台 | 実装済み・文書化済み（In Review） | core-rules.md §3.1 | game/models.dart, tile_state.dart |
| 2 | 移動（1 マス、氷で滑る） | 土台 | 実装済み・文書化済み（In Review） | core-rules.md §3.1 | game/game_controller.dart `_resolveMove` |
| 3 | 衝突と計算（辺の演算子） | 中核 | 実装済み・文書化済み（In Review） | core-rules.md §3.1, §4 | game/game_rules.dart `collide`, operators.dart, tools/v3_rules.py |
| 4 | 床の効果（氷・回転・入替・√・!、使える回数） | 中核 | 実装済み・文書化済み（In Review） | core-rules.md §3.1, §4 | game/game_rules.dart `applyFloorLanding`, floor.dart, edges.dart |
| 5 | 炎タイル | 中核 | 実装済み・文書化済み（In Review） | core-rules.md §3.1 | game/game_rules.dart `canBurn` |
| 6 | 出口（値・範囲・複数） | 中核 | 実装済み・文書化済み（In Review） | core-rules.md §3.1 | game/models.dart `ExitSpec`, game_controller.dart `attemptExit` |
| 7 | 手数（par・limit）、クリアと失敗 | 中核 | 実装済み・文書化済み（In Review） | core-rules.md §3.1, §4 | game_controller.dart `_checkEnd`, tools/v3_solver.py `analyze` |
| 8 | もどす・やり直す・ヒント（1 手目だけ） | 補助 | 実装済み・文書化済み（In Review） | core-rules.md §3.1 | game_controller.dart `undo` `restart` `peekHint`, tools/build_course.py |
| 9 | 面とコース（60 面、ブロック構成、検証） | 内容 | 実装済み・一部文書化（core-rules.md §6・§7） | 専用文書なし | tools/v3_levels.py, v3_solver.py, build_course.py, assets/levels/main_course.json |
| 10 | 進捗と記録（クリア・最少手数・ノーヒント） | 補助 | 実装済み・文書なし | なし | services/progress_service.dart |
| 11 | 画面の流れ（ホーム → ステージ選択 → プレイ → 結果） | 表示 | 実装済み・文書なし（design-review.md で点検） | なし | screens/*.dart |
| 12 | 操作と手ごたえ（スワイプ／タップ、行き先表示、メッセージ、演出） | 表示 | 実装済み・文書なし（design-review.md で点検） | なし | widgets/puzzle_board.dart, move_preview_widget.dart, exit_marker_widget.dart, clear_celebration.dart |
| 13 | 遊びかた（? の説明） | 表示 | 実装済み・文書なし（design-review.md で点検） | なし | widgets/app_sheets.dart `showHelpSheet` |
| 14 | 音と触覚 | 磨き | 実装済み（音はニャンドクの生成音から作る）・文書なし | なし | services/sound_service.dart, assets/audio, tools/make_sfx.py |
| 15 | 設定（音の入切）・テストツール | 補助 | 実装済み・文書なし | なし | widgets/app_sheets.dart |

## 依存の向き

- 1・2 → 3・4・5・6 → 7 → 8
- 9 は 3〜7 の規則（tools/v3_rules.py）に依存し、7 の par / limit と 8 のヒントを作る。
- 10〜15 は 1〜9 の結果を見せるだけで、規則には手を出さない（game/ は package:flutter に依存しない）。

## 次に文書を足すなら

1. 面とコース（#9）— ブロック構成、検証の基準（歩き率・密度・アハ・床の必要性）、生成面の選び方。
2. 画面の流れと手ごたえ（#11・#12）— design-review.md の「すぐ直せること」を反映してから。
