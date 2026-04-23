import 'package:flutter/material.dart';

class CreateBookingScreen extends StatelessWidget {
  const CreateBookingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Create Booking')),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: const [
          TextField(decoration: InputDecoration(labelText: 'Pickup address')),
          SizedBox(height: 12),
          TextField(decoration: InputDecoration(labelText: 'Dropoff address')),
          SizedBox(height: 12),
          TextField(decoration: InputDecoration(labelText: 'Recipient name')),
          SizedBox(height: 12),
          TextField(decoration: InputDecoration(labelText: 'Recipient contact')),
          SizedBox(height: 12),
          TextField(decoration: InputDecoration(labelText: 'Item description')),
          SizedBox(height: 16),
          Text(
            'This screen mirrors the Sprint 1 member booking contract. Hook it to the live backend by swapping the demo repository with Dio-backed services.',
          ),
        ],
      ),
    );
  }
}
