# コードレビュー: 数式パズル（number_puzzle 全体）

- 実施: 2026-12-13 / CCGS `/code-review`（lead-programmer・gameplay-programmer として）
- 対象: `number_puzzle/lib/**/*.dart`、`test/*.dart`、`tool/*.dart`、`web/index.html`（＋同じ所の `flutter_bootstrap.js`・`manifest.json`）、`pubspec.yaml`、`tools/build_web.sh`、`tools/deploy_web.sh`。規則の照合に `tools/v3_rules.py`・`tools/v3_solver.py`、実データの確認に `assets/levels/main_course.json`、公開物の確認に `origin/gh-pages` を読んだ。
- 方法: すべて読んで確かめた（コードは変えていない）。この環境には Flutter／Dart が無いので、テスト・analyze・実機表示は**動かしていない**。各指摘の「確度」に、コードとデータで確かめたもの（確認済み）と、実機で見る必要があるもの（要実機確認）を分けて書いた。
- 規則（衝突の成立・床・炎・出口）・面・par・手数の上限を変える提案はしていない。

## 指摘一覧（重い順）

| # | 重さ | 場所 | 一言 |
|---|---|---|---|
| 1 | 重大 | `lib/widgets/puzzle_board.dart:352-357, 101-105` | スワイプの起点がずれ、隣のマスのタイルが動く |
| 2 | 中 | `lib/widgets/puzzle_board.dart:158-163` | 同じ列のタイルを選び直そうとすると、選択中のタイルが動いてしまう |
| 3 | 中 | `lib/widgets/puzzle_board.dart:248` / `lib/game/game_controller.dart:249-253` | ヒントの光が、別のタイルにも出る |
| 4 | 中 | `lib/screens/puzzle_screen.dart:173-176, 184-187` | クリア演出中に「もどす」を押すと、盤が戻ったのに「クリア！」が出る |
| 5 | 中 | `lib/widgets/puzzle_board.dart:437` / `lib/widgets/exit_marker_widget.dart:364, 387` | 5 文字の出口札（40320・11-13 など）が枠に収まらず欠ける |
| 6 | 中 | `lib/game/game_controller.dart:497-527` / `puzzle_board.dart:225-227` | 出口だけ、クリア後・失敗後の操作を止めていない |
| 7 | 中 | `lib/screens/home_screen.dart:192` / `lib/widgets/app_sheets.dart:195-203` | 公開版に「テスト用」があり、確認なしの 1 タップで記録が全部消える |
| 8 | 小 | `lib/services/sound_service.dart:245-270` | 音源 1 つの読み込み失敗で、そのあと全部の効果音が鳴らない |
| 9 | 小 | `lib/widgets/puzzle_board.dart:417-418, 541-560` | 合体を素早く続けると、2 枚目の合体の飛び込みが出ない |
| 10 | 小 | `lib/widgets/puzzle_board.dart:437-454` | 左右の出口札は、外側 18px を押しても反応しない |
| 11 | 小 | `lib/game/game_controller.dart:449-452` | 回数無制限の回転・入替床が来ると落ちる（今のデータには無い） |
| 12 | 小 | `lib/screens/puzzle_screen.dart:227-233` | 「つづきから」で入った面の「レベル選択」がホームへ戻る |
| 13 | 小 | `tools/deploy_web.sh:22` | 公開ビルドに `--pwa-strategy=none` が無く、確認手順も通していない |
| 14 | 小 | `home_screen.dart:148,163` / `app_sheets.dart:197` / `web/index.html:43` ほか | ひらがな分かち書きの文言が残る（CLAUDE.md の決まりと違う） |
| 15 | 小 | `web/manifest.json:6` | ホーム画面に追加したときの起動色が地の色と違う |

あとに「保守の指摘」（#16〜）を続ける。

---

## 重大

### 1. スワイプの起点がずれ、隣のマスのタイルが動く
- **場所**: `lib/widgets/puzzle_board.dart:352-357`（`GestureDetector` の pan）、`:101-105`（`_onPanStart`）、`:113-135`（`_onPanEnd`）
- **何が起きるか**: スマホで、タイルの真ん中から右へなぞると、**右隣のタイル（または空きマス）が動く**／何も起きない。例: 7 と（左辺に −）3 が並ぶ盤で 7 を右へスワイプすると、合体せずに 3 が右へ 1 マス動く。
- **理由**: `GestureDetector` の `dragStartBehavior` が既定の `DragStartBehavior.start` なので、`onPanStart` の `localPosition` は「指を置いた所」ではなく「pan と認められた所」（タッチでは約 36px 動いた後）になる。そこから `_cellAt` で「なぞり始めたマス」を決めているため、起点が進行方向へ約 36px ずれる。マスの大きさは 390 幅の 4×4 盤で約 63px、320 幅で約 46px なので、マスの中央（半分 = 23〜32px）から始めると必ず隣のマスになる。
- **テストが見逃している理由**: `test/board_gesture_test.dart` はマスを 100px で組んでいる（中央 50px + 36px < 100px）。スマホの寸法では再現する。
- **直し方**: `GestureDetector` に `dragStartBehavior: DragStartBehavior.down` を付ける（または `onPanDown` で起点を記録する）。テストに、マス 60px 前後の盤で中央から右へスワイプして合体することを確かめるケースを足す。
- **確度**: コードと Flutter の `DragStartBehavior` の仕様で確認済み。直したあと実機（390×844・320×568）でスワイプして確かめること。

## 中

### 2. 同じ列のタイルを選び直そうとすると、選択中のタイルが動いてしまう
- **場所**: `lib/widgets/puzzle_board.dart:158-163`
- **何が起きるか**: タイル A を選んだまま、同じ行（列）にある別のタイル C をタップすると、C を選び直すつもりでも **A がそちらへ 1 手動き、手数を使う**（間に B があれば合体まで起きる）。違う行・列のタイルなら選び直しになるので、操作の結果が場所によって変わる。
- **直し方**: タップしたマスが、選択中タイルの行き先（`previewMove` の `toRow/toCol`、合体なら相手のマス）と一致するときだけ動かし、それ以外のタイルをタップしたら選び直す。盤には `_previews()` で同じ情報があるので、それを使える。

### 3. ヒントの光が、別のタイルにも出る
- **場所**: `lib/widgets/puzzle_board.dart:248`（`isHint: c.hintDirection == d`）、`lib/game/game_controller.dart:249-253`（`selectTile` が `hintDirection` を消さない）
- **何が起きるか**: ヒントを見たあと別のタイルを選ぶと、そのタイルの「同じ向き」の行き先にもヒントの光が出る。間違った手をヒントとして見せることになる。
- **直し方**: ヒント対象のタイル id も覚えておき、`selectedTileId == hintTileId && hintDirection == d` のときだけ光らせる（または `selectTile` で別タイルを選んだら `hintDirection` を消す）。`test/hint_test.dart` に「別のタイルを選んだらヒントの向きが出ない」を足す。

### 4. クリア演出中に「もどす」を押すと、盤が戻ったのに「クリア！」が出る
- **場所**: `lib/screens/puzzle_screen.dart:173-176`（ツール行の `onUndo`）、`:184-187`、`lib/widgets/clear_celebration.dart:46`（演出は `IgnorePointer` で操作を通す）
- **何が起きるか**: クリア直後の 1.1 秒の演出中も下のボタンが押せる。「もどす」を押すと盤は最後のタイルが戻った状態になるが、`_celebrating` を下ろしていないので演出は続き、終わると「クリア！」のダイアログが出る。「次へ」で進めてしまう。
- **直し方**: 演出中はツール行（と盤）を止める（`_celebrating` の間は `onUndo/onReset/onHint` を null にする、または演出の下に `AbsorbPointer`）。少なくとも `onUndo` を `_undoAndClearDialog` と同じく `_celebrating = false` にする。

### 5. 5 文字の出口札（40320・11-13 など）が枠に収まらず欠ける
- **場所**: `lib/widgets/puzzle_board.dart:437`（札の枠 60×40 固定）、`lib/widgets/exit_marker_widget.dart:364`（左右の余白 11px＋枠線）、`:387`（15px の太字）
- **何が起きるか**: 札の中で文字に使える幅は約 35px しかない。15px 太字の数字は 1 文字 8.5〜9px なので、5 文字は 42〜45px になり、2 行に折り返して高さ 40 からはみ出し、下が切れる。対象は 5 面目（15-16）、39 面目（11-13）、40 面目（15-17）、57 面目（40320）。出口の数が読めないと解けない。
- **直し方**: 文字を `FittedBox(fit: BoxFit.scaleDown)` で包んで 1 行に収める（`maxLines: 1`、`softWrap: false`）。枠の幅は今の 60 のままにしておけば、隣の出口と重ならない。
- **確度**: 寸法の計算では確認済み。実際の欠け方は実機で見ること（Web では `SFMono-Regular`/`Menlo` が読み込まれず別の書体になるので、幅が少し変わる）。

### 6. 出口だけ、クリア後・失敗後の操作を止めていない
- **場所**: `lib/game/game_controller.dart:497-527`（`attemptExit` が `_cleared/_failed` を見ない）、`lib/widgets/puzzle_board.dart:225-227`
- **何が起きるか**: 盤のタップとスワイプは終わった後は無視するが、出口の札は無視しない。
  - クリア演出中に札を押すと「出口のマスにタイルがありません」が出る。
  - 手数オーバーの直後（ダイアログが出るまでの 1 フレーム）や、ブラウザの「戻る」でダイアログを閉じた後に、出口に条件を満たすタイルがあると、上限を超えた手で出せる。最後の 1 枚なら `_checkEnd` が `isCleared` を立て、`isFailed` と両方 true になり、上限超えでクリアとして記録される。
- **直し方**: `attemptExit` の頭で `if (_cleared || _failed) return null;`。UI の `_onExitTap` にも同じ確認を置く。

### 7. 公開版に「テスト用」があり、確認なしの 1 タップで記録が全部消える
- **場所**: `lib/screens/home_screen.dart:192-200`、`lib/widgets/app_sheets.dart:195-203`
- **何が起きるか**: ホーム右下の「テスト用」から「きろくを ぜんぶ けす」を押すと、確認なしで全ステージの記録が消え、戻せない。蛇パズルと同じ方針で出していると書かれているので残すのはよいが、誤って押したときの守りが無い。
- **直し方**: 「消す」を押したら確認のダイアログ（「全部の記録を消します。元に戻せません」＋消す／やめる）を挟む。公開版で出さないなら `kReleaseMode` の時は隠すか、URL の `?test=1` のときだけ出す。どちらにするかは持ち主に聞く。

## 小

### 8. 音源 1 つの読み込み失敗で、そのあと全部の効果音が鳴らない
- **場所**: `lib/services/sound_service.dart:245-257`（`Future.wait` で 13 個まとめて準備）、`:259-263`（`await init()` が try の外）、`lib/screens/puzzle_screen.dart:48`（`onSound` は戻り値の Future を捨てる）
- **何が起きるか**: Web で 1 つでも `setSourceAsset` が失敗すると `_initFuture` が失敗のまま残り、以後の `playEvent` は全部例外で終わる（捕まえる所が無く、コンソールに未処理の例外が出続ける）。
- **直し方**: `_prepareSfxPlayer` の中で失敗を捕まえ、その音だけ登録しない。`playEvent` 全体を try で包む。
- **iOS Safari について**: 効果音はすべてタップの処理の中から鳴らしているので、再生の制限には基本的にかからない。ただ `await init()`・`await seek()` を挟んでから `resume()` しているので、初回のタップで鳴らない端末がないか実機で確かめること（要実機確認）。

### 9. 合体を素早く続けると、2 枚目の合体の飛び込みが出ない
- **場所**: `lib/widgets/puzzle_board.dart:417-418`（`_FlyingGhost` に key が無い）、`:541-560`
- **何が起きるか**: 0.22 秒以内に 2 回合体すると、1 つ目の飛び込みが消えるときに 2 つ目の表示が 1 つ目の状態（到着済み・透明）を引き継ぎ、2 つ目の飛び込みが見えない。
- **直し方**: `_FlyingGhost(key: ObjectKey(g), ...)`。

### 10. 左右の出口札は、外側 18px を押しても反応しない
- **場所**: `lib/widgets/puzzle_board.dart:437-454`（左の札は `left = 44 - 60 - 2 = -18`）
- **何が起きるか**: 札の当たり判定の一部が盤の `SizedBox` の外に出ている。Flutter は親の外側を押しても子に届かないので、左右の札の外寄りを押すと無反応になる。上下の札は収まっている。
- **直し方**: 札の当たり判定（60×40）が余白 44px の中に収まるよう、左右の札は幅を 44 にして中の絵だけはみ出させる。または盤の `SizedBox` の左右に 18px ずつ足す。

### 11. 回数無制限の回転・入替床が来ると落ちる（今のデータには無い）
- **場所**: `lib/game/game_controller.dart:449-452`
- **何が起きるか**: `uses` の無い rotate/swap/sqrt/fact 床に止まると `applyFloorLanding` は `spend: true` を返し、`level.floorAt(...)!.uses!` が null で例外になる。`tools/v3_solver.py` の `_spend_charge` は制限の無い床では何もしないので、ここだけ Python とずれている。今の 60 面には該当する床が無いことを確認した。
- **直し方**: `_floorCharges` に鍵が無いときは何もしない（Python と同じ）。

### 12. 「つづきから」で入った面の「レベル選択」がホームへ戻る
- **場所**: `lib/screens/puzzle_screen.dart:227-233`
- **何が起きるか**: クリアのダイアログの「レベル選択」は画面を 1 つ戻すだけなので、ホームの「つづきから」から入った面ではホームに戻る。
- **直し方**: 文言を「もどる」にするか、ホームから来た時はステージ選択を開く。

### 13. 公開ビルドに `--pwa-strategy=none` が無く、確認手順も通していない
- **場所**: `tools/deploy_web.sh:22`
- **何が起きるか**: 今の Flutter はどちらでも自分を解除するだけの Service Worker を出すので（`origin/gh-pages` の `flutter_service_worker.js` で確認）、古い画面が残る事故は今は起きない。ただ CLAUDE.md の決まり（`--pwa-strategy=none`）と公開スクリプトが食い違っているのと、公開の前に `replay_solutions` も `flutter analyze` も通していない。GitHub Pages は `main.dart.js` を最大 10 分キャッシュするので、公開直後に遊ぶと古い版が出ることがある。
- **直し方**: `deploy_web.sh` のビルドに `--pwa-strategy=none` を足し、ビルドの前に `dart run tool/run_rules_check.dart`・`dart run tool/replay_solutions.dart`・`flutter analyze` を走らせて、失敗したら止める。公開後に確かめるときは再読み込みを 1 回してもらう。

### 14. ひらがな分かち書きの文言が残る
- **場所**: `home_screen.dart:148`（「タイルをぶつけて 出口へ はこぼう」）、`:163`（「ステージを えらぶ」）、`app_sheets.dart:197`（「きろくを ぜんぶ けす」）、`:201`、`puzzle_screen.dart:130`（「のこり」）、`:316`（「もどす」）、`app_header.dart:55`（「もどる」）、`web/index.html:43`（「スマホを たてに してね」）
- **直し方**: CLAUDE.md の決まりどおり漢字まじりにする（例: 「ステージを選ぶ」「記録を全部消す」「残り」「戻す」「スマホを縦にしてください」）。ニャンドク・shared-ui と同じ言い方にそろえる。日本語フォントは使う字だけ切り出しているので、`tools/font/build_jp_font.mjs` で作り直すのを忘れないこと。

### 15. ホーム画面に追加したときの起動色が地の色と違う
- **場所**: `web/manifest.json:6-7`（`#0a122e`）、`web/index.html:21,49`（`#0b0a0d`）
- **何が起きるか**: ホーム画面から起動すると、一瞬紺色が出てから黒地になる。
- **直し方**: `background_color`・`theme_color` を `#0b0a0d` にそろえる。

---

## 保守の指摘（これからの磨き込みで効いてくるもの）

16. **Dart と Python の一致を、最短手順の再生でしか確かめていない**。`tool/replay_solutions.dart` は通る手しか試さないので、「動けない手」「氷で滑ってから合体できない相手に当たる」「床に入れない」「炎」などの分かれ道がずれても気付けない。`tools/testvectors.json` は v2（演算子ブロック）時代の形で、今の規則の検証には使われていない。→ Python 側で各面の到達できる局面すべての遷移（手・結果の局面）を書き出し、Dart の `GameController.previewMove`／`attemptExit` で同じ局面から同じ結果になるかを突き合わせる差分テストを足す（`tool/` に素の Dart で）。古い `testvectors.json` と `gen_testvectors.py` は消すか作り直す。
17. **`_openLevel` がホームとステージ選択に同じものが 2 つ**（`home_screen.dart:82-98`、`level_select_screen.dart:58-75`）。#12 の直しもここに入るので、1 か所（例: `lib/screens/level_launcher.dart`）にまとめる。
18. **`GameController` の `tiles` が公開の可変リスト**で、UI から書き換えられる。`List.unmodifiable` で見せるか getter にする。あわせて `attemptMove`（86 行）・`_resolveMove`（100 行）が CCGS の 40 行目安を大きく超えているので、合体・炎・移動の確定を小さな関数に分ける（規則は変えない）。
19. **画面の文言がゲーム層にある**（`game_controller.dart:287, 346, 353, 364-366, 489-494, 500, 505`）。`lib/game` は純粋な Dart のまま、理由を enum で返して文言は UI 側で決める形にすると、文言の見直し（#14）でゲーム層を触らずに済む。
20. **終わった後の操作を止める判定が 3 か所に分かれている**（`_resolveMove` の `_cleared/_failed`、盤の `_onCellTap/_onPanEnd`、ツール行の `hintAvailable`）。#4 と #6 はその抜け。「今は操作を受け付けるか」を `GameController.acceptsInput` 1 つにまとめ、演出中は画面側で止める。
21. **`dragStartBehavior` や寸法に依存する操作のテストが 100px のマスだけ**（`test/board_gesture_test.dart:20`）。スマホの寸法（マス 46px・63px）でも同じテストを回すようにパラメータ化する。#1 はこれで捕まる。
22. **`pubspec.yaml:2` の description が「A new Flutter project.」のまま**、`version: 1.0.0+1` のまま。iOS 申請の前に直す。
23. **出口札の書体 `SFMono-Regular`/`Menlo`/`Consolas` は Web に無い**（`exit_marker_widget.dart:384-385`、`app_theme.dart:56`）。Web と iOS で数字の幅と形が変わる。数字用の書体を 1 つ同梱するか、同梱済みの NotoSansJP の等幅数字（`fontFeatures: [FontFeature.tabularFigures()]`）に寄せる。

## CCGS の型での判定

- **Engine Specialist Findings**: NOT ASSESSED — no engine configured（`engine.name` が `project.yaml` に無い。Flutter は CCGS のエンジン表に無いため、汎用の programmer として見た）
- **Testability**: N/A — ストーリーの指定なし（全体レビュー）。ただし #16・#21 の穴あり。
- **ADR Compliance**: NO ADRS FOUND（`docs/architecture/` に ADR が無い）
- **Standards Compliance**: 3/6（doc コメントは概ね付いている・設定はデータから読む・層は分かれている／40 行超の関数あり・`Operators` の静的レジストリ・具体クラス依存）
- **Architecture**: MINOR ISSUES（#19・#20。`lib/game` が Flutter に依存しない分け方はよくできている）
- **SOLID**: MINOR ISSUES（#18）
- **Game-Specific Concerns**: #1〜#6、#9
- **よくできている点**: 規則が `game_rules.dart` に純粋関数として集まり、`previewMove` と `attemptMove` が同じ `_resolveMove` を通るのでプレビューと実際がずれない。`floor.dart` の switch を網羅にして新しい床の対応漏れをコンパイルで捕まえる作り。アニメーションの `AnimationController` はすべて dispose 済み、遅延の `setState` はすべて `mounted` を確かめている。保存の失敗を握りつぶして遊びを止めない作り。`deploy_web.sh` の worktree だけを触る安全策。
- **Required Changes**: #1、#2〜#7
- **Verdict: CHANGES REQUIRED**
