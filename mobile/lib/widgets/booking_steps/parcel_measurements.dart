import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../config/test_keys.dart';
import '../../utils/validators.dart';

/// Required measurements shared by every booking creation form.
/// Keys are supplied by the caller so each flow retains its automation contract.
class ParcelMeasurements extends StatelessWidget {
  const ParcelMeasurements({
    super.key,
    required this.lengthController,
    required this.widthController,
    required this.heightController,
    required this.weightController,
    required this.lengthKey,
    required this.widthKey,
    required this.heightKey,
    required this.weightKey,
    required this.weightUnit,
    required this.onWeightUnitChanged,
    required this.weightUnitKey,
  });

  final TextEditingController lengthController;
  final TextEditingController widthController;
  final TextEditingController heightController;
  final TextEditingController weightController;
  final Key lengthKey;
  final Key widthKey;
  final Key heightKey;
  final Key weightKey;
  final Key weightUnitKey;
  final WeightUnit weightUnit;
  final ValueChanged<WeightUnit> onWeightUnitChanged;

  Widget _field(
    TextEditingController controller,
    Key fieldKey,
    String label,
    String unit,
    String hint, {
    bool isWeight = false,
  }) => TestKeys.semantics(
    fieldKey,
    TextFormField(
      key: fieldKey,
      controller: controller,
      keyboardType: isWeight && weightUnit == WeightUnit.g
          ? TextInputType.number
          : const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: unit == 'g'
          ? [FilteringTextInputFormatter.digitsOnly]
          : InputFormatters.decimal(decimalPlaces: isWeight ? 3 : 2),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) => Validators.parcelMeasurement(
        value,
        label: label,
        isWeight: isWeight,
        weightUnit: weightUnit,
      ),
      decoration: InputDecoration(
        labelText: '$label ($unit) *',
        floatingLabelBehavior: FloatingLabelBehavior.always,
        hintText: hint,
        suffixText: unit,
        errorMaxLines: 3,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'Parcel Size & Weight',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      const SizedBox(height: 6),
      const Text('Max 100 x 100 x 100 cm, up to 2 kg'),
      const SizedBox(height: 16),
      // Two columns keep labels and field-specific errors legible on phones.
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _field(lengthController, lengthKey, 'Length', 'cm', '30'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _field(widthController, widthKey, 'Width', 'cm', '20'),
          ),
        ],
      ),
      const SizedBox(height: 16),
      Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: _field(heightController, heightKey, 'Height', 'cm', '15'),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Weight unit', style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 4),
                Semantics(
                  label: 'Weight unit',
                  child: TestKeys.semantics(
                    weightUnitKey,
                    SegmentedButton<WeightUnit>(
                      key: weightUnitKey,
                      showSelectedIcon: false,
                      style: SegmentedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        minimumSize: const Size(0, 40),
                        visualDensity: VisualDensity.compact,
                      ),
                      segments: const [
                        ButtonSegment(value: WeightUnit.kg, label: Text('kg')),
                        ButtonSegment(value: WeightUnit.g, label: Text('g')),
                      ],
                      selected: {weightUnit},
                      onSelectionChanged: (selection) {
                        final next = selection.single;
                        if (next == weightUnit) return;
                        final text = weightController.text.trim();
                        final kg = weightKgFrom(text, weightUnit);
                        final wellFormed = weightUnit == WeightUnit.g
                            ? RegExp(r'^\d+$').hasMatch(text)
                            : RegExp(r'^\d*(\.\d{0,3})?$').hasMatch(text);
                        if (kg == null || !wellFormed) {
                          weightController.text = '';
                        } else if (next == WeightUnit.g) {
                          weightController.text = (kg * 1000).round().toString();
                        } else {
                          weightController.text = kg
                              .toStringAsFixed(3)
                              .replaceAll(RegExp(r'0+$'), '')
                              .replaceAll(RegExp(r'\.$'), '');
                        }
                        onWeightUnitChanged(next);
                        // The controller edit revalidates only this field through its
                        // existing AutovalidateMode.onUserInteraction.
                      },
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                _field(
                  weightController,
                  weightKey,
                  'Weight',
                  weightUnit == WeightUnit.kg ? 'kg' : 'g',
                  weightUnit == WeightUnit.kg ? '1.5' : '850',
                  isWeight: true,
                ),
              ],
            ),
          ),
        ],
      ),
    ],
  );
}
