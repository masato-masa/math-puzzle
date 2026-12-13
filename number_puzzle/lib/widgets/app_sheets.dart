import 'package:flutter/material.dart';

import '../game/course.dart';
import '../services/progress_service.dart';
import '../services/settings_service.dart';
import '../theme/app_sizes.dart';
import '../theme/app_theme.dart';

/// 遊び方・設定・テストツール。4 つのゲームで同じ形・同じ文言にしてある。
/// 中身だけ差し替えられるよう、外枠はここにまとめている。
Future<void> _showSheet(
  BuildContext context, {
  required String title,
  required List<Widget> children,
}) {
  return showDialog<void>(
    context: context,
    builder: (context) => Dialog(
      backgroundColor: AppColors.surface,
      insetPadding: const EdgeInsets.all(24),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppSizes.sheetRadius),
        side: const BorderSide(color: AppColors.rule, width: 1.2),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                title,
                textAlign: TextAlign.center,
                style: AppTextStyles.display.copyWith(fontSize: 20),
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    ),
  );
}

Widget _bullet(String text) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('・', style: TextStyle(color: AppColors.textMuted)),
          Expanded(child: Text(text, style: AppTextStyles.body.copyWith(fontSize: 15))),
        ],
      ),
    );

Widget _closeButton(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 6),
      child: ElevatedButton(
        onPressed: () => Navigator.of(context).pop(),
        style: ElevatedButton.styleFrom(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
          minimumSize: const Size.fromHeight(48),
          padding: const EdgeInsets.symmetric(vertical: 12),
        ),
        child: const Text('とじる'),
      ),
    );

/// シートの中に積む行。設定のトグルもテストツールのボタンもこの形。
Widget _row({required Widget child, VoidCallback? onTap, Color? color}) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.ground,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: DefaultTextStyle(
              style: AppTextStyles.body.copyWith(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: color ?? AppColors.textPrimary,
              ),
              child: child,
            ),
          ),
        ),
      ),
    );

const _helpRules = [
  'タイルを動かして隣のタイルにぶつけると、2枚が計算されて1枚になります。',
  'ぶつかる2つの辺のうち、片方だけに演算子（＋ − × ÷）があるときに計算できます。両方にあるときや、どちらにも無いときはぶつかれません。',
  '計算は「動かしたタイル → 相手」の順です。7 を、左の辺に − がある 3 にぶつけると 7 − 3 = 4。',
  '出口の数と同じ数のタイルを出口の隣のマスに置き、出口の印を押すと外に出せます。「15〜16」の出口は、その範囲の数なら出せます。',
  'タイルをすべて出し切ればクリア。動かす・ぶつける・出すは、どれも1手です。のこりの手数が0になったらやり直しです。',
  '炎のタイルは、ぶつけた相手を燃やして一緒に消えます。出口からは出せません。',
];

const _helpFloors = [
  '≈ 氷: 止まらずに、何かに当たるまで滑ります。',
  '↻ 回転: 止まったタイルの辺の演算子が、時計回りに1つずれます。',
  '⇄ 入替: 止まったタイルの演算子が ＋と−、×と÷ で入れ替わります。',
  '√ 平方根: 値が平方根になります。入れるのは 4・9・16 のような数だけです。',
  '! 階乗: 値が階乗になります（3 → 6）。入れるのは 0〜8 の数だけです。',
  '回転・入替・√・! の床は、決まった回数だけ効きます。床の効果は、動いて止まったときだけです。',
];

const _helpControls = [
  'タイルを押して選び、行き先のマスを押す。または、タイルを動かしたい向きへなぞる。',
  '選ぶと、動ける先に金の枠、合体できる相手に金の角かっこが出ます。',
  '出口の隣にあるタイルは、出口の向きへなぞっても出せます。',
  '下のボタンで「もどす」「やり直す」「ヒント」。ヒントは1手目だけ使えます。',
];

Widget _helpHeading(String text) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 8),
      child: Text(text, style: AppTextStyles.body.copyWith(fontWeight: FontWeight.w700)),
    );

Future<void> showHelpSheet(BuildContext context) {
  return _showSheet(
    context,
    title: '遊び方',
    children: [
      ..._helpRules.map(_bullet),
      _helpHeading('床'),
      ..._helpFloors.map(_bullet),
      _helpHeading('操作'),
      ..._helpControls.map(_bullet),
      _closeButton(context),
    ],
  );
}

/// 設定。今は音の入切だけ。増やすときもここに行を足す。
Future<void> showSettingsSheet(
  BuildContext context, {
  required SettingsService settings,
  required ValueChanged<bool> onSfxChanged,
}) {
  return _showSheet(
    context,
    title: '設定',
    children: [
      StatefulBuilder(
        builder: (context, setSheetState) => _row(
          child: Row(
            children: [
              const Expanded(child: Text('効果音')),
              Switch(
                value: settings.sfxEnabled,
                activeThumbColor: AppColors.goldDeep,
                activeTrackColor: AppColors.gold,
                onChanged: (v) {
                  onSfxChanged(v);
                  setSheetState(() {});
                },
              ),
            ],
          ),
        ),
      ),
      _closeButton(context),
    ],
  );
}

/// テストツール。本番の操作導線には出さず、ホーム右下の小さなピルからだけ開く
/// （蛇パズル snake-puzzle/src/app/test.tsx と同じ方針）。
Future<void> showDevSheet(
  BuildContext context, {
  required List<Course> courses,
  required ProgressService progress,
  required VoidCallback onChanged,
}) {
  final levels = {
    for (final c in courses)
      for (final l in c.levels) l.levelId: l.par,
  };

  var status = '';
  var armedWipe = false;

  return _showSheet(
    context,
    title: 'テストツール',
    children: [
      StatefulBuilder(
        builder: (context, setSheetState) => Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                '本番では使わない、動作確認用のボタンです。',
                textAlign: TextAlign.center,
                style: AppTextStyles.caption,
              ),
            ),
            _row(
              child: const Text('全ステージ開放'),
              onTap: () async {
                await progress.unlockAllForTesting(levels);
                onChanged();
                setSheetState(() => status = '${levels.length} ステージをクリア済みにしました。');
              },
            ),
            _row(
              color: AppColors.warn,
              child: Text(armedWipe ? 'もう一度押すと消します' : '記録をすべて消す'),
              onTap: () async {
                // 押し間違いで消えないよう、2 回押して初めて消す。
                if (!armedWipe) {
                  setSheetState(() {
                    armedWipe = true;
                    status = 'クリアの記録がすべて消えます。';
                  });
                  return;
                }
                await progress.clearAll();
                onChanged();
                setSheetState(() {
                  armedWipe = false;
                  status = '記録を消しました。';
                });
              },
            ),
            SizedBox(
              height: 20,
              child: Text(
                status,
                textAlign: TextAlign.center,
                style: AppTextStyles.caption.copyWith(color: AppColors.gold),
              ),
            ),
            _closeButton(context),
          ],
        ),
      ),
    ],
  );
}
