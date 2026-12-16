import 'package:flutter/material.dart';

import '../models.dart';
import '../store.dart';
import '../theme.dart';
import '../util.dart';
import '../widgets/common.dart';

class QualityScreen extends StatelessWidget {
  const QualityScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final s = StoreScope.of(context);
    return ScreenBody(children: [
      const ModuleBanner(
        icon: Icons.verified_rounded,
        title: 'Quality Control',
        subtitle: 'Accepted vs defective pairs for every production run.',
        color: AppColors.green,
      ),
      const SectionTitle('Quality Overview'),
      ResponsiveGrid(minTileWidth: 150, children: [
        StatTile(
          icon: Icons.verified_rounded,
          label: 'Overall Quality Rate',
          color: _rateColor(s.overallQualityRate),
          value: CountUp(value: s.overallQualityRate, format: (v) => '${v.toStringAsFixed(1)}%'),
        ),
        StatTile(
          icon: Icons.check_circle_rounded,
          label: 'Accepted',
          color: AppColors.green,
          value: CountUp(value: s.totalAcceptedPairs, format: (v) => '${fmtInt(v)} pairs'),
        ),
        StatTile(
          icon: Icons.cancel_rounded,
          label: 'Defective',
          color: AppColors.red,
          value: CountUp(value: s.totalDefectivePairs, format: (v) => '${fmtInt(v)} pairs'),
        ),
      ]),
      const SectionTitle('Quality by Production Run'),
      if (s.productions.isEmpty)
        const AppCard(
          child: EmptyState(
            icon: Icons.fact_check_outlined,
            title: 'No quality data yet',
            hint: 'Quality results appear when production is recorded.',
          ),
        )
      else
        ResponsiveGrid(minTileWidth: 330, children: [
          for (final p in s.productions) _QualityCard(p: p),
        ]),
    ]);
  }
}

Color _rateColor(double r) => r >= 95 ? AppColors.green : (r >= 80 ? AppColors.orange : AppColors.red);

class _QualityCard extends StatelessWidget {
  final Production p;
  const _QualityCard({required this.p});

  @override
  Widget build(BuildContext context) {
    final rate = p.qualityRate;
    final c = _rateColor(rate);
    return AppCard(
      child: Row(children: [
        SizedBox(
          width: 86,
          height: 86,
          child: Stack(alignment: Alignment.center, children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: rate / 100),
              duration: const Duration(milliseconds: 1000),
              curve: Curves.easeOutCubic,
              builder: (context, v, _) => SizedBox(
                width: 86,
                height: 86,
                child: CircularProgressIndicator(
                  value: v,
                  strokeWidth: 9,
                  strokeCap: StrokeCap.round,
                  backgroundColor: c.withValues(alpha: 0.15),
                  color: c,
                ),
              ),
            ),
            CountUp(
              value: rate,
              format: (v) => '${v.toStringAsFixed(1)}%',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: c),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(p.article,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: AppColors.ink)),
            Text('Machine ${p.machine}  -  ${fmtDate(p.date)}',
                style: const TextStyle(color: AppColors.muted, fontSize: 12.5)),
            const SizedBox(height: 8),
            Text('Total: ${fmtInt(p.totalPairs)} pairs', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('Accepted: ${fmtInt(p.acceptedPairs)} pairs',
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.green)),
            Text('Defective: ${fmtInt(p.defectivePairs)} pairs',
                style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.red)),
          ]),
        ),
      ]),
    );
  }
}
