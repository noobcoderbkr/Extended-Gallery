import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'sr1_controller.dart';
import 'sr1_models.dart';

class Sr1Panel extends StatelessWidget {
  const Sr1Panel({super.key, required this.controller});
  final Sr1Controller controller;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final automaticStatus = controller.emergencyStopped
          ? '비상정지'
          : controller.automaticMotionActive
          ? '자동 동작 중'
          : controller.enabled
          ? '자동 동작 대기'
          : '자동 동작 꺼짐';

      return Drawer(
        width: math.min(420, MediaQuery.sizeOf(context).width),
        backgroundColor: colors.surface,
        surfaceTintColor: Colors.transparent,
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 12, 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('SR1 자동 제어', style: theme.textTheme.titleLarge),
                          Text(
                            automaticStatus,
                            style: theme.textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'SR1 패널 닫기',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  children: [
                    _section(context, '자동 패턴', Icons.auto_awesome_outlined, [
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('AI 자동 패턴'),
                        subtitle: Text(
                          controller.enabled &&
                                  !controller.galleryReadyForMotion
                              ? '사진을 열고 슬라이드쇼를 재생하면 자동 동작합니다.'
                              : '다음 이미지를 미리 분석합니다.',
                        ),
                        value: controller.enabled,
                        onChanged: controller.setEnabled,
                      ),
                    ]),
                    _connectionSection(context),
                    _section(context, '동작 범위', Icons.tune_rounded, [
                      _ValueLabel(
                        label: '스트로크 범위',
                        value:
                            '${controller.range.start.round()}–${controller.range.end.round()}%',
                      ),
                      RangeSlider(
                        min: 0,
                        max: 100,
                        divisions: 100,
                        values: RangeValues(
                          controller.range.start,
                          controller.range.end,
                        ),
                        labels: RangeLabels(
                          '${controller.range.start.round()}%',
                          '${controller.range.end.round()}%',
                        ),
                        onChanged: controller.testingRange
                            ? null
                            : (value) =>
                                  controller.setRange(value.start, value.end),
                      ),
                      _ValueLabel(
                        label: 'BPM 범위',
                        value:
                            '${controller.minimumBpm}–${controller.maximumBpm} BPM',
                      ),
                      RangeSlider(
                        min: 8,
                        max: 80,
                        divisions: 72,
                        values: RangeValues(
                          controller.minimumBpm.toDouble(),
                          controller.maximumBpm.toDouble(),
                        ),
                        labels: RangeLabels(
                          '${controller.minimumBpm} BPM',
                          '${controller.maximumBpm} BPM',
                        ),
                        onChanged: (value) => controller.setBpmRange(
                          value.start.round(),
                          value.end.round(),
                        ),
                      ),
                      _ValueLabel(
                        label: '실시간 불규칙성',
                        value:
                            '${(controller.irregularityScale * 100).round()}%',
                      ),
                      Slider(
                        min: 0,
                        max: 1,
                        divisions: 20,
                        value: controller.irregularityScale,
                        onChanged: controller.setIrregularity,
                      ),
                      OutlinedButton.icon(
                        onPressed:
                            controller.connected &&
                                !controller.testingRange &&
                                !controller.emergencyStopped
                            ? controller.testStrokeRange
                            : null,
                        icon: _busyIcon(
                          controller.testingRange,
                          Icons.swap_vert_rounded,
                        ),
                        label: Text(
                          controller.testingRange
                              ? '범위 테스트 중…'
                              : '아래 → 위 범위 테스트',
                        ),
                      ),
                    ]),
                    _section(context, '이미지 분석', Icons.image_search_rounded, [
                      FilledButton.tonalIcon(
                        onPressed:
                            controller.currentPath == null ||
                                controller.recognizingCurrent
                            ? null
                            : controller.recognizeCurrentImage,
                        icon: _busyIcon(
                          controller.recognizingCurrent,
                          Icons.refresh_rounded,
                        ),
                        label: Text(
                          controller.recognizingCurrent
                              ? '현재 이미지 분석 중…'
                              : '현재 이미지 분석',
                        ),
                      ),
                      const SizedBox(height: 12),
                      _analysisCard(
                        context,
                        '현재 이미지',
                        controller.currentPath,
                        controller.current,
                      ),
                      const SizedBox(height: 8),
                      _analysisCard(
                        context,
                        '다음 이미지',
                        controller.nextPath,
                        controller.next,
                      ),
                    ]),
                    if (controller.diagnostic case final message?)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Text(message, style: theme.textTheme.bodySmall),
                      ),
                    if (controller.error case final error?)
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 4,
                        ),
                        child: Text(
                          error,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: colors.error,
                        foregroundColor: colors.onError,
                      ),
                      onPressed: controller.stop,
                      icon: const Icon(Icons.stop_circle_outlined),
                      label: const Text('비상정지'),
                    ),
                    if (controller.emergencyStopped)
                      TextButton.icon(
                        onPressed: controller.resume,
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('안전 확인 후 수동 재개'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _connectionSection(BuildContext context) {
    final isUsb = controller.connectionKind == Sr1ConnectionKind.usbSerial;
    final editable = !controller.connecting && !controller.connected;
    final ports = controller.availableSerialPorts;
    final port = isUsb ? controller.serialPort : controller.bluetoothPort;
    final selected = ports.contains(port) ? port : null;
    final colors = Theme.of(context).colorScheme;
    return _section(context, '장치 연결', Icons.cable_rounded, [
      DropdownButtonFormField<Sr1ConnectionKind>(
        initialValue: controller.connectionKind,
        isExpanded: true,
        decoration: _field('연결 방식'),
        items: const [
          DropdownMenuItem(
            value: Sr1ConnectionKind.usbSerial,
            child: Text('USB Serial · TCode v0.3'),
          ),
          DropdownMenuItem(
            value: Sr1ConnectionKind.bluetoothSpp,
            child: Text('Bluetooth SPP · FUNOSR'),
          ),
        ],
        onChanged: editable
            ? (value) {
                if (value != null) controller.setConnectionKind(value);
              }
            : null,
      ),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              key: ValueKey((isUsb, ports.join(','), selected)),
              initialValue: selected,
              isExpanded: true,
              decoration: _field(isUsb ? 'USB COM 포트' : 'Bluetooth COM 포트'),
              hint: const Text('감지된 포트 없음'),
              items: [
                for (final port in ports)
                  DropdownMenuItem(value: port, child: Text(port)),
              ],
              onChanged: editable
                  ? (value) {
                      if (value == null) return;
                      if (isUsb) {
                        controller.serialPort = value;
                      } else {
                        controller.bluetoothPort = value;
                      }
                    }
                  : null,
            ),
          ),
          const SizedBox(width: 4),
          IconButton(
            tooltip: '포트 새로고침',
            onPressed: editable
                ? (isUsb
                      ? controller.refreshSerialPorts
                      : controller.refreshBluetoothPorts)
                : null,
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      if (isUsb) ...[
        const SizedBox(height: 10),
        DropdownButtonFormField<int>(
          initialValue: controller.serialBaudRate,
          decoration: _field('전송 속도'),
          items: const [
            DropdownMenuItem(value: 9600, child: Text('9600 baud')),
            DropdownMenuItem(value: 115200, child: Text('115200 baud')),
          ],
          onChanged: editable
              ? (value) {
                  if (value != null) controller.serialBaudRate = value;
                }
              : null,
        ),
      ] else ...[
        const SizedBox(height: 8),
        Text(
          'Windows에서 FUNOSR를 페어링한 뒤 COM 포트를 선택하세요.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: controller.connecting
                  ? null
                  : (controller.connected
                        ? controller.disconnect
                        : controller.connect),
              icon: _busyIcon(
                controller.connecting,
                controller.connected
                    ? Icons.link_off_rounded
                    : Icons.link_rounded,
              ),
              label: Text(controller.connected ? '연결 해제' : '연결'),
            ),
          ),
          const SizedBox(width: 12),
          Text(
            controller.connecting
                ? '연결 중'
                : controller.connected
                ? '연결됨'
                : '미연결',
            style: TextStyle(
              color: controller.connected
                  ? colors.primary
                  : colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    ]);
  }

  InputDecoration _field(String label) => InputDecoration(
    labelText: label,
    isDense: true,
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
  );

  Widget _section(
    BuildContext context,
    String title,
    IconData icon,
    List<Widget> children,
  ) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: theme.colorScheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: theme.colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    icon,
                    size: 18,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(title, style: theme.textTheme.titleSmall),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      ),
    );
  }

  Widget _analysisCard(
    BuildContext context,
    String title,
    String? path,
    Sr1Analysis analysis,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final poses = analysis.poseTags;
    final bpm = analysis.bpm.clamp(
      controller.minimumBpm,
      controller.maximumBpm,
    );
    final irregularity = controller.irregularityScale;
    final motion = analysis.motion;
    final range = controller.range;
    int position(double fraction) =>
        (range.start + fraction.clamp(0.0, 1.0) * (range.end - range.start))
            .round();
    final low = position(motion.center - motion.strokeWidth / 2);
    final high = position(motion.center + motion.strokeWidth / 2);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: colors.surfaceContainerHighest,
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ValueLabel(label: title, value: path == null ? '—' : '$bpm BPM'),
            const SizedBox(height: 4),
            Text(
              path == null
                  ? '표시할 이미지 없음'
                  : analysis.fromModel
                  ? '${motion.energy} · 기준 스트로크 $low–$high%'
                  : controller.enabled
                  ? '기본 패턴 · 분석 결과 대기'
                  : '기본 패턴 · 자동 분석 꺼짐',
              style: theme.textTheme.bodySmall,
            ),
            if (path != null) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 46,
                child: CustomPaint(
                  painter: _MotionPreviewPainter(
                    analysis.motion,
                    irregularity,
                    colors.outline,
                    colors.onSurface,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (analysis.fromModel) ...[
                if (analysis.contextHints.isNotEmpty)
                  Text(
                    analysis.contextHints.join(' · '),
                    style: theme.textTheme.bodySmall,
                  ),
                Text(
                  '주기 변동 ±${(analysis.motion.periodVariation * irregularity * 100).round()}% · '
                  '피크 투 피크 ±${(analysis.motion.peakVariation * irregularity * 100).round()}%',
                  style: theme.textTheme.bodySmall,
                ),
                Text(
                  poses.isEmpty ? '검출된 체위 없음' : poses.join(' · '),
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

Widget _busyIcon(bool busy, IconData icon) => busy
    ? const SizedBox.square(
        dimension: 15,
        child: CircularProgressIndicator(strokeWidth: 2),
      )
    : Icon(icon);

class _MotionPreviewPainter extends CustomPainter {
  const _MotionPreviewPainter(
    this.motion,
    this.irregularity,
    this.baseline,
    this.line,
  );

  final GeneratedMotionProfile motion;
  final double irregularity;
  final Color baseline;
  final Color line;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawLine(
      Offset(0, size.height / 2),
      Offset(size.width, size.height / 2),
      Paint()..color = baseline,
    );
    final path = Path();
    final paint = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 1.8;
    final periods = [
      motion.periodScale(0, irregularity),
      motion.periodScale(1, irregularity),
    ];
    final total = periods[0] + periods[1];
    for (var index = 0; index <= 80; index++) {
      final elapsed = index / 80 * total;
      final cycle = elapsed < periods[0] ? 0 : 1;
      final phase = (elapsed - (cycle == 0 ? 0 : periods[0])) / periods[cycle];
      final value = motion.position(phase, irregularity, cycle: cycle);
      final x = size.width * index / 80;
      final y = 3 + (size.height - 6) * (1 - value);
      if (index == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MotionPreviewPainter oldDelegate) =>
      oldDelegate.motion != motion ||
      oldDelegate.irregularity != irregularity ||
      oldDelegate.baseline != baseline ||
      oldDelegate.line != line;
}

class _ValueLabel extends StatelessWidget {
  const _ValueLabel({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      const SizedBox(width: 8),
      Text(
        value,
        style: Theme.of(context).textTheme.bodySmall
            ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    ],
  );
}
