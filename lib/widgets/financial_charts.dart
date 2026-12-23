import 'package:fl_chart/fl_chart.dart';
import 'package:material_ui/material_ui.dart';

import '../models/monthly_summary.dart';
import '../theme/app_theme.dart';
import '../utils/money.dart';

/// Barras de ingresos, gastos y ahorro del mes.
class IncomeExpenseChart extends StatelessWidget {
  const IncomeExpenseChart({super.key, required this.summary});

  final MonthlySummary summary;

  @override
  Widget build(BuildContext context) {
    final bars = [
      ('Ingresos', summary.totalIncome, AppColors.income),
      ('Gastos', summary.totalExpenses, AppColors.expense),
      (
        'Ahorro',
        summary.netSavings < 0 ? 0.0 : summary.netSavings,
        AppColors.savings,
      ),
    ];
    final maxValue = bars.map((b) => b.$2).fold(1.0, (a, b) => a > b ? a : b);

    if (bars.every((b) => b.$2 == 0)) {
      return const _ChartCard(
        title: 'Ingresos, gastos y ahorro',
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('Todavía no hay movimientos este mes.'),
        ),
      );
    }

    return _ChartCard(
      title: 'Ingresos, gastos y ahorro',
      child: SizedBox(
        height: 200,
        child: BarChart(
          BarChartData(
            maxY: maxValue * 1.25,
            alignment: BarChartAlignment.spaceAround,
            barTouchData: BarTouchData(
              enabled: true,
              touchTooltipData: BarTouchTooltipData(
                getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                  formatMoney(rod.toY),
                  const TextStyle(color: Colors.white, fontSize: 12),
                ),
              ),
            ),
            barGroups: [
              for (var i = 0; i < bars.length; i++)
                BarChartGroupData(
                  x: i,
                  barRods: [
                    BarChartRodData(
                      toY: bars[i].$2,
                      color: bars[i].$3,
                      width: 36,
                      borderRadius: BorderRadius.circular(6),
                    ),
                  ],
                ),
            ],
            titlesData: FlTitlesData(
              topTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 24,
                  getTitlesWidget: (value, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(
                      _compact(bars[value.toInt()].$2),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              ),
              rightTitles: const AxisTitles(),
              leftTitles: const AxisTitles(),
              bottomTitles: AxisTitles(
                sideTitles: SideTitles(
                  showTitles: true,
                  reservedSize: 30,
                  getTitlesWidget: (value, meta) => SideTitleWidget(
                    meta: meta,
                    child: Text(bars[value.toInt()].$1),
                  ),
                ),
              ),
            ),
            borderData: FlBorderData(show: false),
            gridData: const FlGridData(show: false),
          ),
        ),
      ),
    );
  }

  /// "4,1 M" o "350 mil" para que la etiqueta quepa sobre la barra.
  static String _compact(double value) {
    if (value >= 1000000) {
      return '${(value / 1000000).toStringAsFixed(1).replaceAll('.', ',')} M';
    }
    if (value >= 1000) return '${(value / 1000).round()} mil';
    return value.toStringAsFixed(0);
  }
}

/// Barras con el gasto de cada día del mes.
class DailySpendingChart extends StatelessWidget {
  const DailySpendingChart({
    super.key,
    required this.spentByDay,
    required this.caption,
  });

  /// El índice 0 es el día 1.
  final List<double> spentByDay;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final highest = spentByDay.fold(0.0, (a, b) => a > b ? a : b);
    return _ChartCard(
      title: 'Gasto por día',
      child: highest == 0
          ? const Text('Todavía no hay gastos este mes.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(caption),
                const SizedBox(height: 16),
                SizedBox(
                  height: 140,
                  child: BarChart(
                    BarChartData(
                      maxY: highest * 1.1,
                      alignment: BarChartAlignment.spaceBetween,
                      barTouchData: BarTouchData(
                        touchTooltipData: BarTouchTooltipData(
                          fitInsideHorizontally: true,
                          fitInsideVertically: true,
                          getTooltipItem: (group, _, rod, _) => BarTooltipItem(
                            'Día ${group.x}\n${formatMoney(rod.toY)}',
                            const TextStyle(color: Colors.white, fontSize: 12),
                          ),
                        ),
                      ),
                      barGroups: [
                        for (var i = 0; i < spentByDay.length; i++)
                          BarChartGroupData(
                            x: i + 1,
                            barRods: [
                              BarChartRodData(
                                toY: spentByDay[i],
                                color: AppColors.expense,
                                width: 6,
                                borderRadius: BorderRadius.circular(3),
                              ),
                            ],
                          ),
                      ],
                      titlesData: FlTitlesData(
                        topTitles: const AxisTitles(),
                        rightTitles: const AxisTitles(),
                        leftTitles: const AxisTitles(),
                        bottomTitles: AxisTitles(
                          sideTitles: SideTitles(
                            showTitles: true,
                            reservedSize: 24,
                            getTitlesWidget: (value, meta) {
                              final day = value.toInt();
                              final show = day == 1 || day % 5 == 0;
                              return SideTitleWidget(
                                meta: meta,
                                child: Text(
                                  show ? '$day' : '',
                                  style: const TextStyle(fontSize: 11),
                                ),
                              );
                            },
                          ),
                        ),
                      ),
                      borderData: FlBorderData(show: false),
                      gridData: const FlGridData(show: false),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

/// Gráfico circular de gastos por categoría, con porcentajes.
class ExpensesByCategoryChart extends StatelessWidget {
  const ExpensesByCategoryChart({super.key, required this.summary});

  final MonthlySummary summary;

  @override
  Widget build(BuildContext context) {
    final categories = summary.categoryTotals;
    final total = summary.totalExpenses;

    return _ChartCard(
      title: 'Gastos por categoría',
      child: categories.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: Text('Todavía no hay gastos este mes.')),
            )
          : Column(
              children: [
                SizedBox(
                  height: 180,
                  child: PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 40,
                      sections: [
                        for (var i = 0; i < categories.length; i++)
                          PieChartSectionData(
                            value: categories[i].total,
                            color: AppColors.chart[i % AppColors.chart.length],
                            radius: 50,
                            showTitle: false,
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < categories.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      children: [
                        Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: AppColors.chart[i % AppColors.chart.length],
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(categories[i].category)),
                        Text(
                          '${(categories[i].total / total * 100).toStringAsFixed(0)} %',
                          style: TextStyle(color: Colors.grey.shade700),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          formatMoney(categories[i].total),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }
}

/// Avance de todas las metas de ahorro.
class SavingsProgressCard extends StatelessWidget {
  const SavingsProgressCard({super.key, required this.summary, this.onTap});

  final MonthlySummary summary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final progress = summary.savingsProgress;
    return _ChartCard(
      title: 'Metas de ahorro',
      onTap: onTap,
      child: summary.goalCount == 0
          ? const Text('Crea una meta para ver aquí tu avance.')
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 12,
                  borderRadius: BorderRadius.circular(10),
                  backgroundColor: Colors.grey.shade200,
                  color: AppColors.savings,
                ),
                const SizedBox(height: 10),
                Text(
                  '${formatMoney(summary.totalSaved)} de '
                  '${formatMoney(summary.totalGoalAmount)} '
                  '(${(progress * 100).toStringAsFixed(0)} %)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 4),
                Text(
                  '${summary.completedGoals} de ${summary.goalCount} '
                  '${summary.goalCount == 1 ? 'meta completada' : 'metas completadas'}',
                  style: TextStyle(color: Colors.grey.shade700),
                ),
              ],
            ),
    );
  }
}

class _ChartCard extends StatelessWidget {
  const _ChartCard({required this.title, required this.child, this.onTap});

  final String title;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
