import 'package:flutter/material.dart';

/// Opening hours for pick-up and return: 08:00 to 22:00, every 30 minutes.
final List<String> kTimeSlots = [
  for (var m = 8 * 60; m <= 22 * 60; m += 30)
    '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}',
];

/// Return hours: 08:00 to 19:00 (late returns are not accepted online).
final List<String> kReturnSlots = [for (final t in kTimeSlots) if (t.compareTo('19:00') <= 0) t];

/// A compact "label + hour" selector styled like the homepage search fields.
class TimeSlotField extends StatelessWidget {
  const TimeSlotField({super.key, required this.label, required this.value, required this.onChanged, this.slots});

  final String label;
  final String value;
  final ValueChanged<String> onChanged;
  final List<String>? slots;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .30), borderRadius: BorderRadius.circular(14), border: Border.all(color: Colors.white.withValues(alpha: .42))),
        child: Row(children: [
          const Icon(Icons.schedule_rounded, color: Color(0xFF245B4B), size: 19),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, style: const TextStyle(color: Color(0xFF718079), fontSize: 9, letterSpacing: 1.1, fontWeight: FontWeight.w900)),
              DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: (slots ?? kTimeSlots).contains(value) ? value : (slots ?? kTimeSlots).first,
                  isDense: true,
                  isExpanded: true,
                  menuMaxHeight: 320,
                  style: const TextStyle(color: Color(0xFF172521), fontSize: 12, fontWeight: FontWeight.w800),
                  items: [for (final t in (slots ?? kTimeSlots)) DropdownMenuItem(value: t, child: Text(t))],
                  onChanged: (v) {
                    if (v != null) onChanged(v);
                  },
                ),
              ),
            ]),
          ),
        ]),
      );
}
