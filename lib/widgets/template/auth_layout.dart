import 'package:flutter/material.dart';

import '../../theme/app_colors.dart';
import '../../theme/app_radius.dart';

class AuthLayout extends StatelessWidget {
  final Widget child;
  final Widget? leading;

  const AuthLayout({super.key, required this.child, this.leading});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: Container(
            width: 360,
            margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
            decoration: BoxDecoration(
              color: AppColors.inputFill,
              border: Border.all(color: AppColors.cardBorder),
              borderRadius: BorderRadius.circular(AppRadius.large),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (leading != null) leading!,
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 로그인 화면에 보여주는 온하루 심볼.
class AuthSymbol extends StatelessWidget {
  const AuthSymbol({super.key});

  @override
  Widget build(BuildContext context) {
    return Image.asset(
      'assets/branding/onharu-symbol.png',
      width: 96,
      height: 96,
      semanticLabel: '온하루',
    );
  }
}
