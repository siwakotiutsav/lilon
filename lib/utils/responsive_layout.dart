import 'package:material_ui/material_ui.dart';

/// Adaptive viewport breakpoints for LILON across mobile, tablet, and PC desktop.
enum LilonScreenSize {
  /// Phones and narrow windows (< 600 px) -> Bottom NavigationBar.
  mobile,

  /// Tablets (including Android tablets, 600..899 px) ->
  /// Compact NavigationRail + 2-column content grids.
  tablet,

  /// Windows, macOS, Linux PCs & large landscape tablets (>= 900 px) ->
  /// True PC-first desktop workspace with fixed left sidebar, top utility bar,
  /// multi-column grids, and split master-detail panes.
  desktop,
}

class ResponsiveLayout {
  static const double mobileBreakpoint = 600.0;
  static const double desktopBreakpoint = 900.0;
  static const double maxWorkspaceWidth = 1280.0;
  static const double maxLearnPathWidth = 1160.0;
  static const double maxLessonWidth = 780.0;

  static LilonScreenSize ofWidth(double width) {
    if (width >= desktopBreakpoint) return LilonScreenSize.desktop;
    if (width >= mobileBreakpoint) return LilonScreenSize.tablet;
    return LilonScreenSize.mobile;
  }

  static LilonScreenSize of(BuildContext context) {
    return ofWidth(MediaQuery.sizeOf(context).width);
  }

  static bool isDesktopWidth(double width) => width >= desktopBreakpoint;
  static bool isTabletWidth(double width) =>
      width >= mobileBreakpoint && width < desktopBreakpoint;
  static bool isMobileWidth(double width) => width < mobileBreakpoint;

  /// Returns ideal card grid column count for the available width.
  static int gridColumnsForWidth(double width, {int maxColumns = 3}) {
    if (width >= 1060) return maxColumns.clamp(1, 3);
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
