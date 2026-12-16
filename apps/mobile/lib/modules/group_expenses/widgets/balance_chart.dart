import 'package:flutter/material.dart';

import '../../../core/app_theme.dart';
import '../../../core/formatters.dart';
import '../../../models/models.dart';

/// Diverging per-member balance chart: one row per member, sorted by net
/// (most owed first). A hairline marks zero; bars grow right in green for
/// people who get money back and left in orange for people who owe, scaled
/// to the largest balance.
class BalanceChart extends StatelessWidget {
  final List<BalanceRow> balances;
  final String currentUserId;
  final String currency;

  const BalanceChart({
    super.key,
    required this.balances,
    required this.currentUserId,
    required this.currency,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final rows = [...balances]..sort((a, b) => b.balance.compareTo(a.balance));
    final maxAbs = rows.fold<double>(
      0,
      (max, row) => row.balance.abs() > max ? row.balance.abs() : max,
    );

    return Semantics(
      label: 'Balances',
      child: Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _BalanceBarRow(
              name: rows[i].memberId == currentUserId
                  ? 'You'
                  : firstName(rows[i].displayName),
              isYou: rows[i].memberId == currentUserId,
              balance: rows[i].balance,
              fraction: maxAbs <= 0.005 ? 0 : rows[i].balance.abs() / maxAbs,
              currency: currency,
              owedColor: colors.owed,
              oweColor: colors.owe,
            ),
          ],
        ],
      ),
    );
  }
}

class _BalanceBarRow extends StatelessWidget {
  final String name;
  final bool isYou;
  final double balance;
  final double fraction;
  final String currency;
  final Color owedColor;
  final Color oweColor;

  const _BalanceBarRow({
    required this.name,
    required this.isYou,
    required this.balance,
    required this.fraction,
    required this.currency,
    required this.owedColor,
    required this.oweColor,
  });

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final settled = balance.abs() <= 0.005;
    final positive = balance > 0;
    final color = settled ? colors.text2 : (positive ? owedColor : oweColor);
    final label = settled
        ? formatCurrency(0, currency)
        : '${positive ? '+' : '−'}${formatCurrency(balance.abs(), currency)}';

    return Semantics(
      label:
          '$name ${settled
              ? 'settled'
              : positive
              ? 'gets back $label'
              : 'owes $label'}',
      excludeSemantics: true,
      child: Row(
        children: [
          SizedBox(
            width: 58,
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 15,
                height: 20 / 15,
                fontWeight: isYou ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Expanded(
            child: SizedBox(
              height: 22,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final half = constraints.maxWidth / 2;
                  final width = settled
                      ? 0.0
                      : (half * fraction).clamp(3.0, half);
                  return Stack(
                    children: [
                      Positioned(
                        left: half - 0.5,
                        top: 0,
                        bottom: 0,
                        child: Container(width: 1, color: colors.separator),
                      ),
                      if (!settled)
                        Positioned(
                          top: 4,
                          left: positive ? half : null,
                          right: positive ? null : half,
                          child: TweenAnimationBuilder<double>(
                            tween: Tween(end: width),
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOutCubic,
                            builder: (context, value, _) => Container(
                              width: value,
                              height: 14,
                              decoration: BoxDecoration(
                                color: color,
                                borderRadius: BorderRadius.circular(7),
                              ),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
          SizedBox(
            width: 82,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                label,
                textAlign: TextAlign.right,
                maxLines: 1,
                style: moneyStyle(
                  size: 15,
                  weight: FontWeight.w500,
                  color: color,
                  height: 20 / 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
