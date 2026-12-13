# 数式パズル（math-puzzle）

数字タイルを上下左右に動かしてぶつけ、辺に付いた演算子（＋−×÷）で計算して、出口が求める数を出すパズル。Flutter（iOS と Web）。本体は `number_puzzle/`、面の生成と検証は `tools/`（Python）。規則の正本は `number_puzzle/lib/game/game_rules.dart` と `tools/v3_rules.py`（1:1 対応）。

## このゲームの決まりごと（Game Studios より優先）

- 公開: https://masato-masa.github.io/math-puzzle/ （gh-pages ブランチ。`bash tools/deploy_web.sh "説明"`）。直したら確認を待たずに公開まで行う。持ち主は公開ページで遊んで確かめる。master には web のビルド生成物を載せない。
- ゲーム棚（masato-masa/all-game）に載っている。タイトル・説明・絵が変わったら棚の項目も合わせる。
- パズルなので、画面の作り（ホーム・ステージ選択・ボタン・素材・寸法）は ニャンドク（masato-masa/nyandoku）と masato-masa/shared-ui に合わせる。
- 規則（ぶつかった辺の片方だけに演算子があるときに計算が成立する・床の効果・炎・出口）を変えるときは、必ず持ち主に聞く。面・par・手数の上限も同じ。面は手で作らず `tools/v3_levels.py` で検証して作る。
- 絵と音は今あるものを使う。コードで描いた絵・合成した音の素材は持ち主が好まない。新しい絵や音が要るときは /art-bible と /asset-spec で仕様を書き、ChatGPT などで生成したものを使う。
- 画面の文言は漢字まじりの普通の日本語。
- 直したら `dart run tool/run_rules_check.dart`・`dart run tool/replay_solutions.dart`（全面の最短手順の再生）・`flutter analyze`（0 issues）を通し、`flutter test` が動く環境ならそれも通す。スマホ幅（390×844 と 320×568）で見て確かめる。
- Web ビルドは `--pwa-strategy=none` を使う（古い画面がキャッシュで残る事故があった。tools/build_web.sh 参照）。
- コミットは日本語で、何を変えたかが分かる一行。
- 開発機は Windows（Flutter SDK は ASCII パスに置く。number_puzzle/README.md 参照）。

## コマンド

- `cd number_puzzle && flutter pub get && flutter analyze`
- `dart run tool/run_rules_check.dart` / `dart run tool/replay_solutions.dart`
- `bash tools/build_web.sh`（確認用）/ `bash tools/deploy_web.sh "説明"`（公開）

---

# Claude Code Game Studios -- Game Studio Agent Architecture

Indie game development managed through 49 coordinated Claude Code subagents.
Each agent owns a specific domain, enforcing separation of concerns and quality.

## Technology Stack

- **Engine**: Flutter 3.44+（Game Studios の engine 表に無いので `engine.name` は未設定。エンジン専門エージェントは使わず、汎用の programmer 系で扱う）
- **Language**: Dart（`lib/game/` は package:flutter に依存しない純粋な Dart）
- **Version Control**: Git with trunk-based development
- **Build System**: `flutter build web --release --pwa-strategy=none --base-href /math-puzzle/`（iOS は Mac の Xcode）
- **Asset Pipeline**: 面は `tools/v3_levels.py` → `tools/build_course.py` で `number_puzzle/assets/levels/main_course.json`。日本語フォントは `tools/font/build_jp_font.mjs` で使う字だけ切り出す

> **Note**: Engine-specialist agents exist for Godot, Unity, and Unreal with
> dedicated sub-specialists. Use the set matching your engine.

## Project Structure

@.claude/docs/directory-structure.md

## Engine Version Reference

<!-- ENGINE-REFERENCE-IMPORT: the line under this comment is engine-specific,
     and there is none until an engine is set. /setup-engine, the grow's record
     step and /project-settings (engine.name) write
     @docs/engine-reference/<engine>/VERSION.md here for the chosen engine. Skills
     that need the pinned version read that file on demand either way. -->


## Technical Preferences

`project.yaml` at the repo root is the primary config store — engine, specialists,
naming, platform, performance, modes. Skills resolve it via `resolve_config`
(see `.claude/docs/config-resolution.md`).

`.claude/docs/technical-preferences.md` is the **legacy fallback**, read on demand
when a key is absent from `project.yaml`. It is not imported here: before
`/setup-engine` runs it is almost entirely `[TO BE CONFIGURED]` placeholders, and
after it runs `project.yaml` holds the real values.

## Coordination Rules

@.claude/docs/coordination-rules.md

## Collaboration Protocol

**User-driven collaboration, not autonomous execution.**
Every task follows: **Question -> Options -> Decision -> Draft -> Approval**

- Agents MUST ask "May I write this to [filepath]?" before using Write/Edit tools
  (exempt: `active.md` appends, agent memory, a subagent's new file at the path
  its orchestrating skill named; see `.claude/rules/agent-memory.md`)
- Agents MUST show drafts or summaries before requesting approval
- Multi-file changes require explicit approval for the full changeset
- No commits without user instruction
- A skipped or dismissed question is not an answer: act on nothing, re-ask in
  plain text and wait
- Started outside this file's folder? Warn first: hooks, deny rules and the
  ask-first mode load only when Claude Code starts here

See `docs/COLLABORATIVE-DESIGN-PRINCIPLE.md` for full protocol and examples.

> **First session?** Say "make me a game" (`/prototype`), or run `/start` to begin
> the guided onboarding flow.

## Coding Standards

@.claude/docs/coding-standards.md

## Context Management

Read `.claude/docs/context-management.md` on demand — it is a reference, not
session context. Two of its conventions are load-bearing and cited by name
elsewhere in the repo, so they are restated here rather than lost:

- **`production/session-state/active.md` is the session checkpoint.** The file is
  the memory, not the conversation. Read it first after any compaction, crash, or
  `/clear`.
- **Helpers in `.claude/scripts/` emit observations, never verdicts.** A script
  that scores or judges will eventually contradict a mode or override it cannot
  see. (Cited by `artifact-check.sh` and `adr-dep-graph.sh`.)
