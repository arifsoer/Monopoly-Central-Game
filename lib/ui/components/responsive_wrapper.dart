import 'package:flutter/material.dart';
import '../../core/theme/app_theme.dart';

class ResponsiveWrapper extends StatelessWidget {
  final Widget child;
  final double maxWidth;

  const ResponsiveWrapper({
    super.key,
    required this.child,
    this.maxWidth = 800.0, // Roughly 70-80% of typical wide screens, or just fixed max width
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppTheme.backgroundBlue,
      child: Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: maxWidth),
          child: Container(
            color: Colors.white,
            // You can optionally add shadow here if you want it to look like a floating app on desktop
            child: child,
          ),
        ),
      ),
    );
  }
}
