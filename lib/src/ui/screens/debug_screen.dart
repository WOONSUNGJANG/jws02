import 'package:flutter/material.dart';

import 'package:jws_alarm/src/services/app_log.dart';
import 'package:jws_alarm/src/state/route_intents.dart';
import 'package:jws_alarm/src/state/setup_store.dart';
import 'package:jws_alarm/src/ui/widgets/nav_safe_scaffold.dart';

class DebugScreen extends StatelessWidget {
  const DebugScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return NavSafeScaffold(
      backgroundColor: cs.surface,
      appBar: AppBar(title: const Text('디버그 로그')),
      body: AnimatedBuilder(
        animation: Listenable.merge([RouteIntents.instance, SetupStore.instance]),
        builder: (context, _) {
          final ringId = RouteIntents.instance.ringAlarmId;
          final setupDone = SetupStore.instance.completed;
          final lines = AppLog.instance.lines.reversed.toList(growable: false);
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('상태', style: TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 8),
                      Text('setupDone: $setupDone'),
                      Text('ringAlarmId: ${ringId ?? '(null)'}'),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('로그(최신순)', style: TextStyle(fontWeight: FontWeight.w900)),
                      const SizedBox(height: 10),
                      if (lines.isEmpty) const Text('(로그 없음)'),
                      for (final l in lines) ...[
                        SelectableText(
                          l,
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontFamily: 'monospace',
                                color: cs.onSurfaceVariant,
                              ),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

