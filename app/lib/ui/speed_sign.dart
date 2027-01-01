import 'package:material_ui/material_ui.dart';

const _mphPerMeterPerSecond = 2.236936;

/// A little over the limit can be the phone's mistake, and needs no warning.
const _mostMphOver = 5;

/// Shows the speed limit like the sign on the road, and how fast the person goes.
class SpeedSign extends StatelessWidget {
  const SpeedSign({super.key, required this.limit, required this.metersPerSecond});

  /// In miles per hour. Null where nobody knows it.
  final int? limit;

  /// Null when the phone can't tell.
  final double? metersPerSecond;

  @override
  Widget build(BuildContext context) {
    final limit = this.limit;
    final metersPerSecond = this.metersPerSecond;
    return Column(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        if (limit != null) _buildLimit(limit),
        if (metersPerSecond != null)
          _buildSpeed(context, (metersPerSecond * _mphPerMeterPerSecond).round()),
      ],
    );
  }

  /// Black on white in the dark too, because that is how the road's sign looks.
  Widget _buildLimit(int limit) {
    const style = TextStyle(color: Colors.black, fontWeight: FontWeight.w800, height: 1.1);
    return Semantics(
      label: 'Speed limit $limit',
      excludeSemantics: true,
      child: Container(
        width: 64,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(width: 2),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Column(
          children: [
            Text('SPEED\nLIMIT', textAlign: TextAlign.center, style: style.copyWith(fontSize: 12)),
            Text('$limit', style: style.copyWith(fontSize: 28)),
          ],
        ),
      ),
    );
  }

  Widget _buildSpeed(BuildContext context, int speed) {
    final colors = Theme.of(context).colorScheme;
    final limit = this.limit;
    final isTooFast = limit != null && speed > limit + _mostMphOver;
    final textColor = isTooFast ? colors.onError : colors.onSurface;
    return Material(
      color: isTooFast ? colors.error : colors.surfaceContainerLowest,
      elevation: 3,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 64,
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            Text(
              '$speed',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: textColor),
            ),
            Text('mph', style: TextStyle(fontSize: 12, color: textColor)),
          ],
        ),
      ),
    );
  }
}
