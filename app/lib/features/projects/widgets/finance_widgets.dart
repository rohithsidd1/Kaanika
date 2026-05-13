import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

/// Shared design tokens + finance widgets for the Projects section.
///
/// Money is displayed with Indian-locale grouping (₹1,00,000) and signed
/// formatting for deltas. Profit is green, loss is red. Revenue, cost and
/// profit all share the same compact "money block" so the three sit in a
/// readable row on cards and hero panels.

final _inrCompact = NumberFormat.compactCurrency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

final _inrFull = NumberFormat.currency(
  locale: 'en_IN',
  symbol: '₹',
  decimalDigits: 0,
);

String formatMoney(num? amount, {bool compact = false}) {
  if (amount == null) return '—';
  return compact ? _inrCompact.format(amount) : _inrFull.format(amount);
}

String formatMoneySigned(num? amount, {bool compact = false}) {
  if (amount == null) return '—';
  final sign = amount > 0 ? '+' : (amount < 0 ? '−' : '');
  final body = compact
      ? _inrCompact.format(amount.abs())
      : _inrFull.format(amount.abs());
  return '$sign$body';
}

String formatPercent(double? frac) {
  if (frac == null) return '—';
  return '${(frac * 100).toStringAsFixed(0)}%';
}

/// Semantic colour for a positive / negative / neutral delta.
Color profitColor(BuildContext context, num? value) {
  final scheme = Theme.of(context).colorScheme;
  if (value == null) return scheme.onSurfaceVariant;
  if (value > 0) return const Color(0xFF1B8754);
  if (value < 0) return scheme.error;
  return scheme.onSurfaceVariant;
}

Color profitSurface(BuildContext context, num? value) {
  final scheme = Theme.of(context).colorScheme;
  if (value == null) return scheme.surfaceContainerHighest;
  if (value > 0) return const Color(0xFFE8F5EE);
  if (value < 0) return scheme.errorContainer;
  return scheme.surfaceContainerHighest;
}

/// Small uppercase tracked label (e.g. "REVENUE").
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Text(
      text,
      style: TextStyle(
        fontSize: 10.5,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.2,
        color: color ?? scheme.onSurfaceVariant,
      ),
    );
  }
}

/// A compact block: small label on top, large value below.
/// Used inside list cards and the hero summary.
class MoneyBlock extends StatelessWidget {
  const MoneyBlock({
    super.key,
    required this.label,
    required this.value,
    this.color,
    this.compact = true,
    this.bold = true,
    this.fontSize = 16,
  });

  final String label;
  final num? value;
  final Color? color;
  final bool compact;
  final bool bold;
  final double fontSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        FieldLabel(label),
        const SizedBox(height: 4),
        Text(
          formatMoney(value, compact: compact),
          style: TextStyle(
            fontSize: fontSize,
            fontWeight: bold ? FontWeight.w700 : FontWeight.w600,
            color: color ?? Theme.of(context).colorScheme.onSurface,
            height: 1.1,
          ),
        ),
      ],
    );
  }
}

/// A "pill" showing the profit delta with semantic colour.
class ProfitPill extends StatelessWidget {
  const ProfitPill({
    super.key,
    required this.profit,
    this.margin,
    this.compact = true,
  });
  final num? profit;
  final double? margin;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final color = profitColor(context, profit);
    final surface = profitSurface(context, profit);
    final icon = profit == null
        ? Icons.remove
        : (profit! > 0
            ? Icons.trending_up
            : (profit! < 0 ? Icons.trending_down : Icons.trending_flat));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            formatMoneySigned(profit, compact: compact),
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 12.5,
              color: color,
            ),
          ),
          if (margin != null) ...[
            const SizedBox(width: 6),
            Text(
              '·  ${formatPercent(margin)}',
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 12,
                color: color.withValues(alpha: 0.75),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Hero financial card for the Project Detail screen.
///
/// Profit is the focal point: huge typography, signed, semantic colour.
/// Revenue and cost sit beneath in equal-weight side-by-side blocks.
class FinancialHero extends StatelessWidget {
  const FinancialHero({
    super.key,
    required this.revenue,
    required this.cost,
  });

  final num? revenue;
  final num? cost;

  num? get _profit {
    if (revenue == null || cost == null) return null;
    return revenue! - cost!;
  }

  double? get _margin {
    final p = _profit;
    if (p == null || revenue == null || revenue == 0) return null;
    return p / revenue!;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final profit = _profit;
    final margin = _margin;
    final profitC = profitColor(context, profit);
    final empty = revenue == null && cost == null;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.surfaceContainerHigh,
            scheme.surfaceContainerLow,
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.insights_rounded,
                  size: 16, color: scheme.onSurfaceVariant),
              const SizedBox(width: 6),
              FieldLabel(empty ? 'FINANCIALS — NOT SET' : 'FINANCIAL OVERVIEW'),
              const Spacer(),
              if (profit != null)
                ProfitPill(profit: profit, margin: margin, compact: true),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            profit == null ? 'Profit / Loss' : (profit >= 0 ? 'Profit' : 'Loss'),
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
              letterSpacing: 0.3,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            profit == null
                ? '—'
                : formatMoneySigned(profit, compact: false),
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w800,
              color: profitC,
              height: 1.1,
              letterSpacing: -0.5,
            ),
          ),
          if (margin != null) ...[
            const SizedBox(height: 4),
            Text(
              '${formatPercent(margin)} margin on revenue',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w500,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 18),
          _ProfitBar(revenue: revenue, cost: cost),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: _HeroMoneyTile(
                  icon: Icons.south_west_rounded,
                  iconColor: scheme.primary,
                  label: 'REVENUE',
                  hint: 'What client gives',
                  value: revenue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _HeroMoneyTile(
                  icon: Icons.north_east_rounded,
                  iconColor: scheme.tertiary,
                  label: 'COST',
                  hint: 'Raw material',
                  value: cost,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroMoneyTile extends StatelessWidget {
  const _HeroMoneyTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.hint,
    required this.value,
  });
  final IconData icon;
  final Color iconColor;
  final String label;
  final String hint;
  final num? value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 13, color: iconColor),
              const SizedBox(width: 6),
              FieldLabel(label, color: iconColor),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            formatMoney(value, compact: false),
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: scheme.onSurface,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            hint,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

/// Horizontal cost-vs-revenue progress bar. Width of "cost" segment is
/// proportional to cost / revenue; any remainder is profit; if cost > revenue,
/// the bar is fully red with an overflow indicator.
class _ProfitBar extends StatelessWidget {
  const _ProfitBar({required this.revenue, required this.cost});
  final num? revenue;
  final num? cost;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (revenue == null || cost == null || revenue == 0) {
      return Container(
        height: 8,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(999),
        ),
      );
    }
    final r = revenue!.toDouble();
    final c = cost!.toDouble();
    final overflow = c > r;
    final costFrac = (overflow ? 1.0 : (c / r)).clamp(0.0, 1.0);
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth;
      return Stack(
        children: [
          Container(
            height: 8,
            decoration: BoxDecoration(
              color: overflow
                  ? scheme.errorContainer
                  : const Color(0xFFE8F5EE),
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          AnimatedContainer(
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
            height: 8,
            width: w * costFrac,
            decoration: BoxDecoration(
              color: overflow ? scheme.error : scheme.tertiary,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ],
      );
    });
  }
}
