import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 화면 위에 투명 오버레이를 띄워
/// - 전체 터치 잠금(on/off)
/// - 하단 네비게이션바/제스처 영역(앱 UI) 터치 차단(on/off)
/// 을 제공하는 레이어.
///
/// 주의: 안드로이드 "시스템 네비게이션바 버튼" 자체 터치는 앱이 차단할 수 없습니다.
/// 이 위젯은 앱의 콘텐츠가 nav bar 영역까지 그려졌을 때(엣지-투-엣지),
/// 그 아래에 있는 앱 UI가 실수로 눌리는 것을 막는 용도입니다.
class TouchShieldLayer extends StatefulWidget {
  const TouchShieldLayer({
    super.key,
    this.initialLockAll = false,
    this.initialShieldNavArea = true,
    this.showControls = true,
    this.alignment = Alignment.topRight,
    this.margin = const EdgeInsets.all(10),
  });

  final bool initialLockAll;
  final bool initialShieldNavArea;
  final bool showControls;
  final Alignment alignment;
  final EdgeInsets margin;

  @override
  State<TouchShieldLayer> createState() => _TouchShieldLayerState();
}

class _TouchShieldLayerState extends State<TouchShieldLayer> {
  late bool _lockAll;
  late bool _shieldNav;

  @override
  void initState() {
    super.initState();
    _lockAll = widget.initialLockAll;
    _shieldNav = widget.initialShieldNavArea;
  }

  double _navShieldHeight(BuildContext context) {
    final mq = MediaQuery.of(context);
    // 제스처 내비게이션/3버튼 내비게이션 등 환경에 따라 값이 다를 수 있어
    // 가능한 하단 시스템 영역을 최대한 커버한다.
    final h = math.max(
      mq.viewPadding.bottom,
      mq.systemGestureInsets.bottom,
    );
    return h.isFinite ? h : 0;
  }

  @override
  Widget build(BuildContext context) {
    final navH = _navShieldHeight(context);

    return Stack(
      children: [
        if (_lockAll)
          const Positioned.fill(
            child: AbsorbPointer(
              absorbing: true,
              child: ColoredBox(color: Colors.transparent),
            ),
          ),
        if (_shieldNav && navH > 0)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: navH,
            child: const AbsorbPointer(
              absorbing: true,
              child: ColoredBox(color: Colors.transparent),
            ),
          ),
        if (widget.showControls)
          Align(
            alignment: widget.alignment,
            child: Padding(
              padding: widget.margin,
              child: Material(
                color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.70),
                elevation: 1,
                borderRadius: BorderRadius.circular(14),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: _lockAll ? '터치 잠금 해제' : '터치 잠금',
                      onPressed: () => setState(() => _lockAll = !_lockAll),
                      icon: Icon(_lockAll ? Icons.lock_rounded : Icons.lock_open_rounded),
                    ),
                    IconButton(
                      tooltip: _shieldNav ? '네비게이션바 영역 차단 해제' : '네비게이션바 영역 차단',
                      onPressed: () => setState(() => _shieldNav = !_shieldNav),
                      icon: Icon(_shieldNav ? Icons.pan_tool_rounded : Icons.touch_app_rounded),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

