import 'package:flutter/material.dart';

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
  });

  final TextEditingController lengthController;
  final TextEditingController widthController;
  final TextEditingController heightController;
  final TextEditingController weightController;
  final Key lengthKey;
  final Key widthKey;
  final Key heightKey;
  final Key weightKey;

  Widget _field(
    TextEditingController controller,
    Key fieldKey,
    String label,
    String unit,
    String hint,
  ) => TestKeys.semantics(
    fieldKey,
    TextFormField(
      key: fieldKey,
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: InputFormatters.decimal(),
      autovalidateMode: AutovalidateMode.onUserInteraction,
      validator: (value) => Validators.parcelMeasurement(
        value,
        label: label,
        isWeight: unit == 'kg',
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
            child: _field(weightController, weightKey, 'Weight', 'kg', '1.5'),
          ),
        ],
      ),
    ],
  );
}
