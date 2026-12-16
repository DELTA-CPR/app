import 'dart:async';

import 'aim.dart';
import 'models.dart';

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../detection/camera_session.dart';
import '../detection/detection_controller.dart';
import '../detection/player_tracker.dart';
import 'player_status.dart';
import 'code_cards.dart';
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
  Completer<void>? nextFrame;
  AimRules get rules =>
      AimRules(widget.controller.snapshot?.config ?? const {});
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
    nextFrame?.complete();
    nextFrame = null;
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
    nextFrame?.complete();
    camera.dispose();
    super.dispose();
  }

  List<MarkerMapping> aimedTargets(AimRules aim) {
    final frame = camera.frame;
    final controller = widget.controller;
    if (frame == null ||
        frameTime == null ||
        DateTime.now().difference(frameTime!) > aim.window) {
      return [];
    }
    final ids = aim.candidates(players, frame.imageSize);
    return controller.targetsInSight(ids);
  }

  Future<void> fire() async {
    if (nextFrame != null) return;
    final aim = rules;
    final clock = Stopwatch()..start();
    var targets = aimedTargets(aim);
    while (targets.isEmpty && clock.elapsed < aim.window) {
      final pending = nextFrame = Completer<void>();
      await pending.future.timeout(
        aim.window - clock.elapsed,
        onTimeout: () {},
      );
      if (!mounted) return;
      nextFrame = null;
      if (!_foreground ||
          _homeScanning ||
          camera.phase != DetectionPhase.live ||
          widget.controller.isRespawning) {
        return;
      }
      if (clock.elapsed > aim.window) break;
      targets = aimedTargets(aim);
    }
    if (targets.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Žádný dostupný cíl v zaměřovači.')),
      );
      return;
    }
    final result = await widget.controller.fireAtTargets(targets);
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
                if (widget.controller.selfState?.status == 'protected') ...[
                  const SizedBox(width: 16),
                  const Icon(Icons.shield_outlined),
                  const SizedBox(width: 8),
                  const Flexible(child: Text('Ochrana aktivní')),
                ],
              ],
            ),
            if (widget.controller.snapshot?.enabledPowerUps.isNotEmpty ==
                    true &&
                !widget.controller.isRespawning)
              ScanMarkerButton(
                label: 'Sebrat powerup',
                beforeScan: () async {
                  _homeScanning = true;
                  await camera.stopAndWait();
                },
                onScanFinished: () {
                  if (!mounted) return;
                  _homeScanning = false;
                  updatePlayerState();
                },
                onRead: widget.controller.canCollectPowerUp
                    ? (marker) async {
                        final label = await widget.controller.collectPowerUp(
                          marker,
                        );
                        if (!context.mounted) return;
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              label == null
                                  ? widget.controller.actionError ??
                                        'Powerup není dostupný.'
                                  : 'Získáváš: $label',
                            ),
                          ),
                        );
                      }
                    : null,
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
                  if (camera.frame case final frame?)
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final image = applyBoxFit(
                          BoxFit.contain,
                          frame.imageSize,
                          constraints.biggest,
                        ).destination;
                        return Center(
                          child: Icon(
                            Icons.gps_fixed,
                            color: Colors.red,
                            size: image.shortestSide * rules.fraction,
                          ),
                        );
                      },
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
