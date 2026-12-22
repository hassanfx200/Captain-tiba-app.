import 'package:flutter/material.dart';
import '../models.dart';
import '../theme.dart';

/// مراحل رحلة الكابتن: قبول ← في الطريق ← وصلت ← صعود ← بدأت ← انتهت. المرحلة الحالية = أول مرحلة لم تكتمل.
class TripStepper extends StatelessWidget {
  final Trip t;
  const TripStepper(this.t, {super.key});

  @override
  Widget build(BuildContext context) {
    final running = t.status == 'in_progress' || t.status == 'completed';
    final done = [
      t.acked || running,
      t.ontheway || running,
      t.arrived || running,
      t.boarded || running,
      running,
      t.status == 'completed',
    ];
    const labels = ['قبول', 'في الطريق', 'وصلت', 'صعد', 'بدأت', 'انتهت'];
    final cur = done.indexWhere((e) => !e);
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 14, 8, 12),
      decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(22), border: Border.all(color: context.line)),
      child: Row(children: [
        for (var i = 0; i < labels.length; i++) ...[
          Expanded(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: done[i] ? Brand.ok : (i == cur ? Brand.gold : Colors.transparent),
                  border: Border.all(color: done[i] ? Brand.ok : (i == cur ? Brand.gold : context.line), width: 2),
                ),
                child: Icon(done[i] ? Icons.check_rounded : Icons.circle, size: done[i] ? 18 : 8, color: done[i] ? Colors.white : (i == cur ? Colors.white : context.line)),
              ),
              const SizedBox(height: 6),
              Text(labels[i],
                  maxLines: 1,
                  style: TextStyle(fontSize: 11.5, fontWeight: i == cur ? FontWeight.w900 : FontWeight.w600, color: done[i] || i == cur ? context.ink : context.muted)),
            ]),
          ),
        ],
      ]),
    );
  }
}
