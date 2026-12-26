import '../theme/app_text.dart';

import 'package:material_ui/material_ui.dart';

import '../services/match_score.dart';

const _stand = Color(0xff17191a);
const _card = Color(0xff292c2d);
const _yellow = Color(0xffffe81a);

/// 숫자 카드를 넘기는 탁상 점수판. 큰 숫자는 현재 세트 점수, 가운데 작은 숫자는 딴 세트 수.
class ScoreBoard extends StatelessWidget {
  const ScoreBoard({
    super.key,
    required this.score,
    required this.labels,
    this.onAdd,
  });

  final MatchScore score;
  final (String, String) labels;

  /// 큰 숫자 카드를 눌렀을 때. 왼쪽이면 true. null이면 보기 전용입니다.
  final ValueChanged<bool>? onAdd;

  @override
  Widget build(BuildContext context) {
    Widget side(bool left) {
      final value = left ? score.left : score.right;
      final label = left ? labels.$1 : labels.$2;
      final add = onAdd;
      return Expanded(
        flex: 5,
        child: Semantics(
          button: add != null,
          label: add == null ? '$label $value점' : '$label $value점, 누르면 1점 추가',
          excludeSemantics: true,
          child: GestureDetector(
            key: ValueKey(left ? 'score-left' : 'score-right'),
            behavior: HitTestBehavior.opaque,
            onTap: add == null ? null : () => add(left),
            child: Column(
              children: [
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: AppText.family,
                    fontSize: AppText.itemSize,
                    fontWeight: AppText.itemWeight,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                AspectRatio(
                  aspectRatio: .82,
                  child: _FlipCard(value: value, color: _yellow, rings: 2),
                ),
              ],
            ),
          ),
        ),
      );
    }

    Widget small(int value, String label) => Expanded(
      flex: 2,
      child: Semantics(
        label: '$label 세트 $value',
        excludeSemantics: true,
        child: AspectRatio(
          aspectRatio: .62,
          child: _FlipCard(value: value, color: Colors.white, rings: 1),
        ),
      ),
    );

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 18),
      decoration: BoxDecoration(
        color: _stand,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Colors.black26,
            blurRadius: 10,
            offset: Offset(0, 5),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          side(true),
          const SizedBox(width: 8),
          small(score.leftSets, labels.$1),
          const SizedBox(width: 5),
          small(score.rightSets, labels.$2),
          const SizedBox(width: 8),
          side(false),
        ],
      ),
    );
  }
}

class _FlipCard extends StatelessWidget {
  const _FlipCard({
    required this.value,
    required this.color,
    required this.rings,
  });

  final int value;
  final Color color;
  final int rings;

  @override
  Widget build(BuildContext context) {
    return Stack(
      clipBehavior: Clip.none,
      fit: StackFit.expand,
      children: [
        AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 220),
          // 위쪽 고리를 축으로 새 카드가 넘어와 덮입니다.
          transitionBuilder: (child, animation) => AnimatedBuilder(
            animation: animation,
            child: child,
            builder: (_, child) => Transform(
              alignment: Alignment.topCenter,
              transform: Matrix4.identity()
                ..setEntry(3, 2, .0015)
                ..rotateX((1 - animation.value) * 1.5),
              child: child,
            ),
          ),
          child: Container(
            key: ValueKey(value),
            width: double.infinity,
            height: double.infinity,
            padding: const EdgeInsets.fromLTRB(4, 10, 4, 4),
            decoration: BoxDecoration(
              color: _card,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: Colors.white12),
            ),
            child: FittedBox(
              child: Text(
                '$value',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: AppText.family,
                  fontSize: AppText.titleSize,
                  fontWeight: AppText.titleWeight,
                  color: color,
                  height: 1,
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: -5,
          left: 0,
          right: 0,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < rings; i++)
                Container(
                  width: 8,
                  height: 14,
                  decoration: BoxDecoration(
                    color: const Color(0xff0a0b0b),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.white30),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
