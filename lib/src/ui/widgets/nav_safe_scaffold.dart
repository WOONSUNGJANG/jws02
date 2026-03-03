import 'package:flutter/material.dart';

/// 모든 화면에서 Android 네비게이션 바 영역을 정확히 제외하기 위해
/// `SafeArea(bottom: true)`를 강제하는 Scaffold 래퍼입니다.
class NavSafeScaffold extends StatelessWidget {
  const NavSafeScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.floatingActionButton,
    this.backgroundColor,
  });

  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? floatingActionButton;
  final Color? backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: appBar,
      floatingActionButton: floatingActionButton,
      body: SafeArea(
        bottom: true,
        child: MediaQuery.removeViewInsets(
          context: context,
          removeBottom: true,
          child: body,
        ),
      ),
    );
  }
}

