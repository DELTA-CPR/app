import 'dart:ui' as ui;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../detection/camera_session.dart';
import '../detection/detection_controller.dart';
import '../detection/player_tracker.dart';
import 'player_status.dart';
import 'session_controller.dart';

class TargetScreen extends StatefulWidget {
  const TargetScreen({super.key, required this.controller});
  final SessionController controller;
  @override
  State<TargetScreen> createState() => _TargetScreenState();
}

class _TargetScreenState extends State<TargetScreen>
    with WidgetsBindingObserver {
  late final DetectionController camera;
  final tracker = PlayerTracker();
  List<TrackedPlayer> players = [];
  DateTime? frameTime;
  bool _homeScanning = false;
  bool _foreground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    camera = DetectionController(CameraSession.new)..addListener(update);
    widget.controller.addListener(updatePlayerState);
    updatePlayerState();
  }

  void updatePlayerState() {
    if (!_foreground ||
        _homeScanning ||
        widget.controller.isRespawning ||
        widget.controller.snapshot?.status != 'running') {
      camera.stop();
    } else {
      camera.start();
    }
  }

  void update() {
    final frame = camera.frame;
    if (frame != null) {
      frameTime = DateTime.now();
      players = tracker.update(frame, frameTime!);
    } else {
      players = [];
    }
    if (mounted) setState(() {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      updatePlayerState();
    } else {
      camera.stop(suspend: true);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    widget.controller.removeListener(updatePlayerState);
    camera.removeListener(update);
    camera.dispose();
    super.dispose();
  }

  Future<void> fire() async {
    final fresh =
        frameTime != null &&
        DateTime.now().difference(frameTime!) < const Duration(seconds: 1);
    final hits = fresh
        ? players.where((p) => p.box.contains(const ui.Offset(.5, .5))).toList()
        : <TrackedPlayer>[];
    if (hits.length != 1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Žádný jednoznačný cíl v zaměřovači.')),
      );
      return;
    }
    final marker = hits.single.markerId;
    final target = widget.controller.mapping?.markers
        .where((m) => m.markerId == marker)
        .firstOrNull;
    if (target == null || !widget.controller.canFireAt(target)) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Hráč není dostupný.')));
      return;
    }
    final result = await widget.controller.fireAt(target);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result ?? widget.controller.actionError ?? 'Výstřel selhal.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) => Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  onPressed: () => context.go('/lobby'),
                  icon: const Icon(Icons.arrow_back),
                  tooltip: 'Zpět do lobby',
                ),
                const Text('Hra'),
              ],
            ),
            if (widget.controller.isRespawning)
              Flexible(
                child: SingleChildScrollView(
                  child: PlayerStatusCard(
                    controller: widget.controller,
                    beforeScan: () async {
                      _homeScanning = true;
                      await camera.stopAndWait();
                    },
                    onScanFinished: () {
                      if (!mounted) return;
                      _homeScanning = false;
                      updatePlayerState();
                    },
                  ),
                ),
              ),
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (camera.frame case final frame?)
                    Image.memory(
                      frame.jpeg,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    )
                  else
                    Center(
                      child: Text(camera.errorMessage ?? 'Spouštím kameru…'),
                    ),
                  const Center(
                    child: Icon(Icons.gps_fixed, color: Colors.red, size: 64),
                  ),
                ],
              ),
            ),
            if (camera.phase == DetectionPhase.error)
              TextButton(
                onPressed: camera.start,
                child: const Text('Zkusit kameru znovu'),
              ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed:
                      camera.phase == DetectionPhase.live &&
                          !widget.controller.busy &&
                          (widget.controller.selfState?.canShoot ?? false) &&
                          widget.controller.snapshot?.status == 'running' &&
                          widget.controller.connectionStatus ==
                              LobbyConnectionStatus.connected
                      ? fire
                      : null,
                  child: const Text('Výstřel'),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
