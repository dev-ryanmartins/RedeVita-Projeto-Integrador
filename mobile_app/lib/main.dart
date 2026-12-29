import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/router.dart';
import 'core/theme.dart';

void main() {
  runApp(const ProviderScope(child: RedeVitaApp()));
}

class RedeVitaApp extends ConsumerWidget {
  const RedeVitaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    return MaterialApp.router(
      title: 'RedeVita',
      debugShowCheckedModeBanner: false,
      theme: RedeVitaTheme.dark(),
      routerConfig: router,
    );
  }
}
