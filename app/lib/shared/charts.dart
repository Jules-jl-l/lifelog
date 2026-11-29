/// 图表组件：分类占比饼图与收支趋势折线图（基于 fl_chart）。
library;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../core/utils.dart';
import '../data/finance_stats.dart';

class PieSlice {
  const PieSlice({required this.label, required this.amount});

  final String label;
  final int amount;
}

const _palette = <Color>[
  Color(0xFF4E79F5),
  Color(0xFFFF8A3D),
  Color(0xFF27AE60),
  Color(0xFF9B51E0),
  Color(0xFFEB5757),
  Color(0xFF2D9CDB),
  Color(0xFFF2C94C),
  Color(0xFF56CCF2),
  Color(0xFFBB6BD9),
  Color(0xFF6FCF97),
];

class CategoryPieChart extends StatefulWidget {
  const CategoryPieChart({
    super.key,
    required this.slices,
    this.totalLabel = '合计',
  });

  final List<PieSlice> slices;

  /// 圆环中心的总计文案，如「总支出」。
  final String totalLabel;

  @override
  State<CategoryPieChart> createState() => _CategoryPieChartState();
}

class _CategoryPieChartState extends State<CategoryPieChart> {
  /// 当前高亮的分类名，点击图例切换；为空表示都不高亮。
  String? _selectedLabel;

  void _toggle(String label) {
    setState(() => _selectedLabel = _selectedLabel == label ? null : label);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final slices = widget.slices;
    if (slices.isEmpty) {
      return SizedBox(
        height: 220,
        child: Center(
          child: Text(
            '该区间还没有数据',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }

    final total = slices.fold<int>(0, (sum, slice) => sum + slice.amount);
    // 切换周期后原分类可能已不存在，此时不显示高亮。
    final selected = slices.any((slice) => slice.label == _selectedLabel)
        ? _selectedLabel
        : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 220,
          child: Stack(
            alignment: Alignment.center,
            children: [
              PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 52,
                  startDegreeOffset: -90,
                  // 高亮只由图例点击控制，避免手指掠过扇区时的临时反馈。
                  pieTouchData: PieTouchData(enabled: false),
                  sections: [
                    for (var i = 0; i < slices.length; i++)
                      _section(
                        theme: theme,
                        index: i,
                        total: total,
                        selected: selected,
                      ),
                  ],
                ),
              ),
              SizedBox(
                width: 92,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      widget.totalLabel,
                      maxLines: 1,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.outline,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '¥${formatCents(total)}',
                        maxLines: 1,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        // 图例：两列平铺，点击可高亮 / 取消高亮对应扇区。
        LayoutBuilder(
          builder: (context, constraints) {
            final itemWidth = (constraints.maxWidth - 12) / 2;
            return Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (var i = 0; i < slices.length; i++)
                  SizedBox(
                    width: itemWidth,
                    child: _legendItem(theme, i, total, selected),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  PieChartSectionData _section({
    required ThemeData theme,
    required int index,
    required int total,
    required String? selected,
  }) {
    final slice = widget.slices[index];
    final highlighted = slice.label == selected;
    final dimmed = selected != null && !highlighted;
    final ratio = total == 0 ? 0.0 : slice.amount / total;
    return PieChartSectionData(
      value: slice.amount.toDouble(),
      color: _palette[index % _palette.length]
          .withValues(alpha: dimmed ? 0.3 : 1),
      radius: highlighted ? 56 : 52,
      // 占比过小的扇区放不下百分比，容易与相邻扇区压字，
      // 具体名称与占比统一看下方图例。
      title: total == 0 || ratio < 0.06 ? '' : formatRatio(ratio),
      titleStyle: TextStyle(
        fontSize: 11,
        color: Colors.white.withValues(alpha: dimmed ? 0.5 : 1),
        fontWeight: FontWeight.w600,
      ),
    );
  }

  Widget _legendItem(
    ThemeData theme,
    int index,
    int total,
    String? selected,
  ) {
    final slice = widget.slices[index];
    final highlighted = slice.label == selected;
    final color = _palette[index % _palette.length];
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: () => _toggle(slice.label),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(
          color: highlighted
              ? theme.colorScheme.primaryContainer.withValues(alpha: 0.6)
              : null,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                total == 0
                    ? slice.label
                    : '${slice.label} ${formatRatio(slice.amount / total)}',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: highlighted ? FontWeight.w600 : null,
                  color: highlighted
                      ? theme.colorScheme.onPrimaryContainer
                      : null,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TrendLineChart extends StatefulWidget {
  const TrendLineChart({
    super.key,
    required this.points,
    this.average,
    this.averageColor,
  });

  final List<TrendPoint> points;

  /// 平均值的虚线位置（单位：分）；为空或 0 时不画虚线。
  final int? average;

  /// 虚线颜色。
  final Color? averageColor;

  static const incomeColor = Color(0xFF0FDC78);
  static const expenseColor = Color(0xFF80C1FF);

  @override
  State<TrendLineChart> createState() => _TrendLineChartState();
}

class _TrendLineChartState extends State<TrendLineChart> {
  /// 点选后保持选中的桶下标。
  int? _selected;

  int? get _active {
    final index = _selected;
    if (index == null || index < 0 || index >= widget.points.length) {
      return null;
    }
    return index;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final points = widget.points;
    final hasData =
        points.isNotEmpty && points.any((p) => p.income > 0 || p.expense > 0);

    if (!hasData) {
      return SizedBox(
        height: 220,
        child: Center(
          child: Text(
            '该区间还没有数据',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.outline,
            ),
          ),
        ),
      );
    }

    var maxValue = 0;
    for (final point in points) {
      if (point.income > maxValue) maxValue = point.income;
      if (point.expense > maxValue) maxValue = point.expense;
    }
    final maxY = maxValue == 0 ? 100.0 : maxValue * 1.2;

    final bars = [
      _line(points, TrendLineChart.incomeColor, (point) => point.income),
      _line(points, TrendLineChart.expenseColor, (point) => point.expense),
    ];
    final active = _active;
    final average = widget.average;

    // 触摸提示改为常驻竖线：不遮挡曲线，具体数值在图表下方展示。
    final horizontalLines = <HorizontalLine>[
      if (average != null && average > 0)
        HorizontalLine(
          y: average.toDouble(),
          color: (widget.averageColor ?? theme.colorScheme.outline).withValues(
            alpha: 0.8,
          ),
          strokeWidth: 1.4,
          dashArray: const [6, 4],
        ),
    ];
    final verticalLines = <VerticalLine>[
      if (active != null)
        VerticalLine(
          x: active.toDouble(),
          color: theme.colorScheme.primary.withValues(alpha: 0.45),
          strokeWidth: 1.2,
        ),
    ];

    // 一周只有 7 个点，直接显示日号；更长的周期最多 6 个日期标签，
    // 避免小屏或大字体下互相重叠。
    final compact = points.length <= 7;
    final step = compact ? 1 : (points.length / 6).ceil();

    // 按当前字体倍率测量轴标签，取所有刻度里最宽的一条，避免大金额被裁掉。
    final labelStyle =
        theme.textTheme.labelSmall ?? const TextStyle(fontSize: 11);
    final textScaler = MediaQuery.textScalerOf(context);
    double measureWidth(String text) {
      final painter = TextPainter(
        text: TextSpan(text: text, style: labelStyle),
        textDirection: TextDirection.ltr,
        textScaler: textScaler,
      )..layout();
      return painter.width;
    }

    var leftReserved = 0.0;
    for (var index = 0; index <= 4; index++) {
      final width = measureWidth(_formatAxisAmount((maxY * index / 4).round()));
      if (width > leftReserved) leftReserved = width;
    }
    leftReserved += 16;
    final bottomPainter = TextPainter(
      text: TextSpan(text: '10-01', style: labelStyle),
      textDirection: TextDirection.ltr,
      textScaler: textScaler,
    )..layout();
    final bottomReserved = bottomPainter.height + 8;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 240,
          child: Padding(
            padding: const EdgeInsets.only(top: 8),
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: maxY,
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: theme.colorScheme.outlineVariant.withValues(
                      alpha: 0.4,
                    ),
                    strokeWidth: 1,
                  ),
                ),
                borderData: FlBorderData(show: false),
                // 平均值虚线 + 选中日期的竖线指示，均常驻显示。
                extraLinesData: ExtraLinesData(
                  horizontalLines: horizontalLines,
                  verticalLines: verticalLines,
                ),
                lineTouchData: LineTouchData(
                  enabled: true,
                  // 关闭内置触摸浮层，改为自行记录选中日期并绘制竖线。
                  handleBuiltInTouches: false,
                  touchCallback: (event, response) {
                    final spot = response?.lineBarSpots?.firstOrNull;
                    if (spot == null) return;
                    final index = spot.x.round();
                    if (index < 0 || index >= points.length) return;
                    if (index != _selected) {
                      setState(() => _selected = index);
                    }
                  },
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: leftReserved,
                      interval: maxY / 4,
                      getTitlesWidget: (value, meta) => Text(
                        value <= 0 ? '' : _formatAxisAmount(value.round()),
                        maxLines: 1,
                        softWrap: false,
                        textAlign: TextAlign.right,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: theme.colorScheme.outline,
                        ),
                      ),
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: bottomReserved,
                      getTitlesWidget: (value, meta) {
                        final index = value.toInt();
                        if (index < 0 || index >= points.length) {
                          return const SizedBox.shrink();
                        }
                        if (index % step != 0) return const SizedBox.shrink();
                        final bucket = points[index].bucket;
                        return Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            formatAxisBucketLabel(bucket, points.length),
                            maxLines: 1,
                            softWrap: false,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: theme.colorScheme.outline,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineBarsData: bars,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: 2, bottom: 2),
          child: Text(
            _readoutText(),
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  String _readoutText() {
    final index = _active;
    if (index == null) return '点击图表可查看当天数值';
    final point = widget.points[index];
    return '${formatBucketTitle(point.bucket)} · '
        '收入 ¥${formatCents(point.income)}'
        ' · 支出 ¥${formatCents(point.expense)}';
  }

  LineChartBarData _line(
    List<TrendPoint> points,
    Color color,
    int Function(TrendPoint) valueOf,
  ) {
    return LineChartBarData(
      spots: [
        for (var i = 0; i < points.length; i++)
          FlSpot(i.toDouble(), valueOf(points[i]).toDouble()),
      ],
      isCurved: false,
      color: color,
      barWidth: 2,
      dotData: FlDotData(show: points.length <= 12),
    );
  }

  /// Y 轴金额：万元以上用「万」、亿元以上用「亿」，避免大字体下刻度换行。
  String _formatAxisAmount(int cents) {
    final yuan = cents / 100;
    if (yuan >= 100000000) {
      return '¥${(yuan / 100000000).toStringAsFixed(1)}亿';
    }
    if (yuan >= 10000) return '¥${(yuan / 10000).toStringAsFixed(1)}万';
    return '¥${formatCents(cents)}';
  }
}
