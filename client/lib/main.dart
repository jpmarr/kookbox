import 'package:material_ui/material_ui.dart';

void main() {
  runApp(const KookboxApp());
}

class KookboxApp extends StatelessWidget {
  const KookboxApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'kookbox',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF3A7BD5),
          brightness: Brightness.dark,
        ),
      ),
      home: const HelloPage(),
    );
  }
}

class HelloPage extends StatelessWidget {
  const HelloPage({super.key});

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('kookbox', style: textTheme.displayLarge),
            const SizedBox(height: 12),
            Text('social jukebox', style: textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}
