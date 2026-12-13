// Kolom berat bahan baku yang dipakai di beberapa formulir.
// WeightField menyediakan pilihan kg dan gram. parseGrams() menerima koma
// atau titik desimal untuk kg dan mengubah input menjadi gram bilangan bulat.
// Contohnya, 1,075 kg disimpan sebagai 1075 gram.

import 'package:flutter/material.dart';

int? parseGrams(String input, {required bool kg}) {
  final value = input.trim().replaceFirst(',', '.');
  if (!RegExp(kg ? r'^\d{1,7}(?:\.\d{1,3})?$' : r'^\d{1,10}$')
      .hasMatch(value)) {
    return null;
  }
  final parts = value.split('.');
  final grams = kg
      ? int.parse(parts.first) * 1000 +
            (parts.length == 2 ? int.parse(parts.last.padRight(3, '0')) : 0)
      : int.parse(value);
  return grams <= 1000000000 ? grams : null;
}

class WeightField extends StatefulWidget {
  const WeightField(
    this.label,
    this.grams, {
    super.key,
    this.allowZero = false,
    this.readOnly = false,
    this.startInKg = true,
  });
  final String label;
  final TextEditingController grams;
  final bool allowZero, readOnly, startInKg;

  @override
  State<WeightField> createState() => _WeightFieldState();
}

class _WeightFieldState extends State<WeightField> {
  late bool kg = widget.startInKg;

  @override
  Widget build(BuildContext context) {
    final g = int.tryParse(widget.grams.text);
    return TextFormField(
      key: ValueKey(kg),
      initialValue: g == null
          ? ''
          : kg
          ? (g / 1000)
                .toString()
                .replaceFirst(RegExp(r'\.0$'), '')
                .replaceFirst('.', ',')
          : '$g',
      readOnly: widget.readOnly,
      keyboardType: TextInputType.numberWithOptions(decimal: kg),
      decoration: InputDecoration(
        labelText: widget.label,
        helperText: kg
            ? (g == null ? 'Contoh 1,5 kg' : '$g gram')
            : 'Gram utuh',
        suffixIcon: DropdownButtonHideUnderline(
          child: DropdownButton<bool>(
            value: kg,
            items: const [
              DropdownMenuItem(value: true, child: Text('kg')),
              DropdownMenuItem(value: false, child: Text('gram')),
            ],
            onChanged: (value) => setState(() => kg = value!),
          ),
        ),
      ),
      onChanged: (text) => setState(() {
        widget.grams.text = parseGrams(text, kg: kg)?.toString() ?? '';
      }),
      validator: (text) {
        final n = parseGrams(text ?? '', kg: kg);
        if (n == null) {
          return kg
              ? 'Maksimal 3 desimal, hingga 1000000 kg.'
              : 'Masukkan gram utuh hingga 1000000000.';
        }
        return n == 0 && !widget.allowZero
            ? 'Masukkan berat lebih dari nol.'
            : null;
      },
    );
  }
}
