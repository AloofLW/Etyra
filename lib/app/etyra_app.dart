import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/roots/presentation/root_learning_fixture_preview.dart';
import 'composition/providers.dart';
import 'composition/seed_bootstrap.dart';
import 'etyra_theme.dart';

/// Shared app shell and dependency composition owner: conversation 01.
class EtyraApp extends StatelessWidget {
  const EtyraApp({super.key, this.autoImportBundledSeed = false});

  /// Enables one-time idempotent import of the approved bundled seed package
  /// before mounting the main tab shell (enabled in `main.dart`).
  final bool autoImportBundledSeed;

  @override
  Widget build(BuildContext context) => ProviderScope(
    child: CupertinoApp(
      title: 'Etyra',
      debugShowCheckedModeBanner: false,
      theme: EtyraTheme.cupertino,
      home: autoImportBundledSeed
          ? const _BundledSeedBootstrapGate(child: RootLearningFixturePreview())
          : const RootLearningFixturePreview(),
    ),
  );
}

class _BundledSeedBootstrapGate extends ConsumerStatefulWidget {
  const _BundledSeedBootstrapGate({required this.child});
  final Widget child;

  @override
  ConsumerState<_BundledSeedBootstrapGate> createState() =>
      _BundledSeedBootstrapGateState();
}

class _BundledSeedBootstrapGateState
    extends ConsumerState<_BundledSeedBootstrapGate> {
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    try {
      final database = ref.read(appDatabaseProvider);
      await ensureBundledPilotSeedImported(database);
    } finally {
      if (mounted) {
        setState(() => _ready = true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.child;
    return const CupertinoPageScaffold(
      child: Center(child: CupertinoActivityIndicator()),
    );
  }
}
