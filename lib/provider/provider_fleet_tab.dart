import 'package:flutter/material.dart';
import '../format.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'provider_api.dart';
import 'provider_state.dart';

/// عرض فقط: الإدارة هي من تُدخل المركبات والسائقين. هنا يرى المزوّد أسطوله وتواريخ الوثائق.
class ProviderFleetTab extends StatelessWidget {
  final ProviderState st;
  const ProviderFleetTab({super.key, required this.st});

  @override
  Widget build(BuildContext context) {
    final f = st.fleet;
    if (f == null) {
      return st.loading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: st.refreshFleet,
              child: ListView(children: const [
                SizedBox(height: 120),
                EmptyState(icon: Icons.cloud_off_rounded, title: 'تعذّر تحميل الأسطول', hint: 'اسحب للأسفل لإعادة المحاولة.'),
              ]),
            );
    }
    return RefreshIndicator(
      onRefresh: st.refreshFleet,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        Section('المركبات (${f.vehicles.length})', [
          if (f.vehicles.isEmpty) Text('لا مركبات مسجّلة. تضيفها الإدارة من صفحة الناقل.', style: TextStyle(color: context.muted)),
          for (final v in f.vehicles) _VehicleRow(v),
        ]),
        const SizedBox(height: 12),
        Section('السائقون (${f.drivers.length})', [
          if (f.drivers.isEmpty) Text('لا سائقين مسجّلين. تضيفهم الإدارة من صفحة الناقل.', style: TextStyle(color: context.muted)),
          for (final d in f.drivers)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d.name, style: TextStyle(fontWeight: FontWeight.w700, color: context.ink)),
                    Text(
                      [d.phone, if (d.plate.isNotEmpty) '${d.model} ${d.plate}'.trim()].join('  •  '),
                      textDirection: TextDirection.ltr,
                      style: TextStyle(color: context.muted, fontSize: 13),
                    ),
                  ]),
                ),
                if (d.phone.isNotEmpty) IconButton(onPressed: () => callPhone(d.phone), icon: const Icon(Icons.call_rounded)),
              ]),
            ),
        ]),
        const SizedBox(height: 12),
        Text('لتعديل المركبات أو السائقين تواصل مع الإدارة.', textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
      ]),
    );
  }
}

class _VehicleRow extends StatelessWidget {
  final PVehicle v;
  const _VehicleRow(this.v);

  /// لون التاريخ: أحمر إن انتهى، أصفر إن بقي أقل من 30 يومًا.
  Widget _exp(BuildContext c, String label, String date) {
    if (date.isEmpty) return const SizedBox.shrink();
    final d = DateTime.tryParse(date);
    Color col = c.muted;
    if (d != null) {
      final left = d.difference(DateTime.now()).inDays;
      if (left < 0) {
        col = Brand.bad;
      } else if (left <= 30) {
        col = Brand.warn;
      }
    }
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Text('$label: $date', style: TextStyle(fontSize: 12, color: col, fontWeight: col == c.muted ? FontWeight.w400 : FontWeight.w700)),
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.directions_bus_rounded, color: v.active ? context.strong : context.muted),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                [v.model, v.color, v.plate].where((e) => e.isNotEmpty).join(' — '),
                style: TextStyle(fontWeight: FontWeight.w700, color: context.ink),
              ),
              Text('${v.seats} مقاعد${v.vehicleClass.isEmpty ? '' : ' — ${v.vehicleClass}'}${v.active ? '' : ' — متوقفة'}',
                  style: TextStyle(color: v.active ? context.muted : Brand.bad, fontSize: 13)),
              _exp(context, 'الرخصة', v.licenseExpiry),
              _exp(context, 'التأمين', v.insuranceExpiry),
              _exp(context, 'الفحص', v.inspectionExpiry),
            ]),
          ),
        ]),
      );
}
