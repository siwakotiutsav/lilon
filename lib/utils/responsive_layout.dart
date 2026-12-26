import 'package:material_ui/material_ui.dart';

/// Adaptive viewport breakpoints for LILON across mobile, tablet, and desktop.
enum LilonScreenSize {
  /// Phones and narrow windows (< 600 px) -> Bottom NavigationBar.
  mobile,

  /// Tablets (including Android tablets) and medium windows (600..1024 px) ->
  /// Compact NavigationRail + 2-column content grids.
  tablet,

  /// Windows, macOS, Linux desktops and large tablets (> 1024 px) ->
  /// Persistent left sidebar + constrained centered workspace (maxWidth 1180).
  desktop,
}

class ResponsiveLayout {
  static const double mobileBreakpoint = 600.0;
  static const double desktopBreakpoint = 1024.0;
  static const double maxWorkspaceWidth = 1180.0;
  static const double maxLearnPathWidth = 920.0;
  static const double maxLessonWidth = 760.0;

  static LilonScreenSize ofWidth(double width) {
    if (width > desktopBreakpoint) return LilonScreenSize.desktop;
    if (width >= mobileBreakpoint) return LilonScreenSize.tablet;
    return LilonScreenSize.mobile;
  }

  static LilonScreenSize of(BuildContext context) {
    return ofWidth(MediaQuery.sizeOf(context).width);
  }

  static bool isDesktopWidth(double width) => width > desktopBreakpoint;
  static bool isTabletWidth(double width) =>
      width >= mobileBreakpoint && width <= desktopBreakpoint;
  static bool isMobileWidth(double width) => width < mobileBreakpoint;

  /// Returns ideal card grid column count for the available width.
  static int gridColumnsForWidth(double width, {int maxColumns = 3}) {
    if (width >= 1020) return maxColumns.clamp(1, 3);
    if (width >= 640) return 2.clamp(1, maxColumns);
    return 1;
  }
}

/// Centers content horizontally on tablet/desktop viewports so cards, banners,
/// and buttons never stretch unnaturally across ultrawide monitors.
class ResponsiveCenterContainer extends StatelessWidget {
  final Widget child;
  final double maxWidth;
  final EdgeInsetsGeometry? padding;

  const ResponsiveCenterContainer({
    super.key,
    required this.child,
    this.maxWidth = ResponsiveLayout.maxWorkspaceWidth,
    this.padding,
  });

  @override
  Widget build(BuildContext context) {
    Widget content = ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    );
    if (padding != null) {
      content = Padding(padding: padding!, child: content);
    }
    return Align(
      alignment: Alignment.topCenter,
      child: content,
    );
  }
}
