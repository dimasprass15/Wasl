import 'package:flutter/material.dart';

/// Screen Breakpoints based on standard responsive design
class ResponsiveBreakpoints {
  static const double mobile = 600;
  static const double tablet = 1024;
  static const double desktop = 1440;
}

/// Helper extension on BuildContext for responsive checks, orientation, and values
extension ResponsiveContext on BuildContext {
  double get screenWidth => MediaQuery.of(this).size.width;
  double get screenHeight => MediaQuery.of(this).size.height;
  Orientation get orientation => MediaQuery.of(this).orientation;

  bool get isPortrait => orientation == Orientation.portrait;
  bool get isLandscape => orientation == Orientation.landscape;

  bool get isMobile => screenWidth < ResponsiveBreakpoints.mobile;
  bool get isTablet =>
      screenWidth >= ResponsiveBreakpoints.mobile &&
      screenWidth < ResponsiveBreakpoints.tablet;
  bool get isDesktop => screenWidth >= ResponsiveBreakpoints.tablet;

  /// Returns responsive value based on current device screen width & orientation
  T responsiveValue<T>({
    required T mobile,
    T? tablet,
    T? desktop,
    T? landscape,
  }) {
    if (isLandscape && landscape != null) return landscape;
    if (isDesktop && desktop != null) return desktop;
    if (isTablet && tablet != null) return tablet;
    return mobile;
  }
}

/// A clean wrapper widget that constrains content width on larger screens (Tablets, Laptops, Desktops, Landscape)
/// so that UI elements don't uncomfortably stretch horizontally.
class ResponsiveContentContainer extends StatelessWidget {
  final Widget child;
  final double maxContentWidth;
  final EdgeInsetsGeometry? padding;

  const ResponsiveContentContainer({
    super.key,
    required this.child,
    this.maxContentWidth = 1000,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxContentWidth),
        child: Padding(
          padding: padding ?? EdgeInsets.zero,
          child: child,
        ),
      ),
    );
  }
}

/// Responsive builder widget for rendering different layouts for mobile, tablet, desktop, and orientations
class ResponsiveLayout extends StatelessWidget {
  final Widget mobile;
  final Widget? mobileLandscape;
  final Widget? tablet;
  final Widget? desktop;

  const ResponsiveLayout({
    super.key,
    required this.mobile,
    this.mobileLandscape,
    this.tablet,
    this.desktop,
  });

  @override
  Widget build(BuildContext context) {
    if (context.isLandscape && context.isMobile && mobileLandscape != null) {
      return mobileLandscape!;
    }
    if (context.isDesktop && desktop != null) {
      return desktop!;
    }
    if (context.isTablet && tablet != null) {
      return tablet!;
    }
    return mobile;
  }
}
