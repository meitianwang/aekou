import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Aekou')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Text('AI Voice Conversion', style: TextStyle(fontSize: 24)),
            const SizedBox(height: 32),
            FilledButton(
              onPressed: () => context.go('/convert'),
              child: const Text('Start Converting'),
            ),
          ],
        ),
      ),
    );
  }
}
