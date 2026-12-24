import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../theme/app_theme.dart';

/// Duolingo-style 3D raised button that physically presses down on tap.
class TactileButton extends StatefulWidget {
  final VoidCallback? onPressed;
  final Widget child;
  final Color color;
  final Color? shadowColor;
  final double borderRadius;
  final double depth;
  final EdgeInsetsGeometry padding;
  final bool expand;
  final BorderSide? borderSide;

  const TactileButton({
    super.key,
    required this.onPressed,
    required this.child,
    this.color = AppColors.emerald,
    this.shadowColor,
    this.borderRadius = 16,
    this.depth = 5,
    this.padding = const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    this.expand = true,
    this.borderSide,
  });

  @override
  State<TactileButton> createState() => _TactileButtonState();
}

class _TactileButtonState extends State<TactileButton> {
  bool _pressed = false;

  bool get _enabled => widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final faceColor = _enabled
        ? widget.color
        : (isDark ? AppColors.darkBorder : const Color(0xFFE5E5E5));
    final lipColor = _enabled
        ? (widget.shadowColor ?? AppColors.darken(widget.color, 0.14))
        : (isDark ? const Color(0xFF28343C) : const Color(0xFFCCCCCC));

    final currentOffset = (_pressed && _enabled) ? widget.depth : 0.0;

    return GestureDetector(
      onTapDown: _enabled
          ? (_) {
              setState(() => _pressed = true);
              HapticFeedback.lightImpact();
            }
          : null,
      onTapUp: _enabled
          ? (_) {
              setState(() => _pressed = false);
              widget.onPressed?.call();
            }
          : null,
      onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
      child: SizedBox(
        width: widget.expand ? double.infinity : null,
        child: Padding(
          padding: EdgeInsets.only(bottom: widget.depth),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Bottom 3D lip
              Positioned.fill(
                top: widget.depth,
                bottom: -widget.depth,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: lipColor,
                    borderRadius: BorderRadius.circular(widget.borderRadius),
                  ),
                ),
              ),
              // Pressable top face
              AnimatedContainer(
                duration: const Duration(milliseconds: 70),
                curve: Curves.easeOut,
                transform: Matrix4.translationValues(0, currentOffset, 0),
                padding: widget.padding,
                decoration: BoxDecoration(
                  color: faceColor,
                  borderRadius: BorderRadius.circular(widget.borderRadius),
                  border: widget.borderSide != null
                      ? Border.fromBorderSide(widget.borderSide!)
                      : null,
                ),
                child: Center(
                  widthFactor: widget.expand ? null : 1.0,
                  child: DefaultTextStyle.merge(
                    style: TextStyle(
                      color: _enabled
                          ? Colors.white
                          : (isDark
                              ? AppColors.darkSubtext
                              : const Color(0xFFAFAFAF)),
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                      letterSpacing: 0.4,
                    ),
                    child: widget.child,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tactile raised chip used for Word Bank tiles, Match Pairs, and option cards.
class TactileTile extends StatefulWidget {
  final VoidCallback? onTap;
  final Widget child;
  final bool selected;
  final bool correct;
  final bool wrong;
  final bool disabled;
  final EdgeInsetsGeometry padding;
  final double borderRadius;

  const TactileTile({
    super.key,
    required this.onTap,
    required this.child,
    this.selected = false,
    this.correct = false,
    this.wrong = false,
    this.disabled = false,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.borderRadius = 14,
  });

  @override
  State<TactileTile> createState() => _TactileTileState();
}

class _TactileTileState extends State<TactileTile> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    Color bg = isDark ? AppColors.darkSurface : Colors.white;
    Color border = isDark ? AppColors.darkBorder : AppColors.lightBorder;

    if (widget.correct) {
      bg = isDark ? const Color(0xFF1F3B17) : AppColors.emeraldSoft;
      border = AppColors.emerald;
    } else if (widget.wrong) {
      bg = isDark ? const Color(0xFF421E22) : AppColors.coralSoft;
      border = AppColors.coral;
    } else if (widget.selected) {
      bg = isDark ? const Color(0xFF163547) : AppColors.skySoft;
      border = AppColors.sky;
    }

    final enabled = !widget.disabled && widget.onTap != null;
    final offset = (_pressed && enabled) ? 3.0 : 0.0;

    return GestureDetector(
      onTapDown: enabled
          ? (_) {
              setState(() => _pressed = true);
              HapticFeedback.selectionClick();
            }
          : null,
      onTapUp: enabled
          ? (_) {
              setState(() => _pressed = false);
              widget.onTap?.call();
            }
          : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      child: AnimatedScale(
        scale: (_pressed && enabled) ? 0.95 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutBack,
        child: AnimatedOpacity(
          opacity: widget.disabled ? 0.34 : 1.0,
          duration: const Duration(milliseconds: 160),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  top: 3,
                  bottom: -3,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: border,
                      borderRadius: BorderRadius.circular(widget.borderRadius),
                    ),
                  ),
                ),
                AnimatedContainer(
                  duration: const Duration(milliseconds: 70),
                  curve: Curves.easeOut,
                  transform: Matrix4.translationValues(0, offset, 0),
                  padding: widget.padding,
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(widget.borderRadius),
                    border: Border.all(color: border, width: 2),
                  ),
                  child: widget.child,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Circular 3D skill-tree node with optional progress ring and press animation.
class TactilePathNode extends StatefulWidget {
  final VoidCallback onTap;
  final Color color;
  final IconData icon;
  final double progress; // 0..1
  final bool completed;
  final bool isCurrent;
  final String? badgeText;

  const TactilePathNode({
    super.key,
    required this.onTap,
    required this.color,
    required this.icon,
    this.progress = 0,
    this.completed = false,
    this.isCurrent = false,
    this.badgeText,
  });

  @override
  State<TactilePathNode> createState() => _TactilePathNodeState();
}

class _TactilePathNodeState extends State<TactilePathNode> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final baseColor = widget.completed ? AppColors.gold : widget.color;
    final lipColor = widget.completed
        ? AppColors.goldDark
        : AppColors.darken(widget.color, 0.16);
    const double size = 72;
    const double depth = 7;

    return GestureDetector(
      onTapDown: (_) {
        setState(() => _pressed = true);
        HapticFeedback.lightImpact();
      },
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: SizedBox(
        width: size + 24,
        height: size + 24,
        child: Stack(
          alignment: Alignment.center,
          children: [
            if (widget.isCurrent || widget.progress > 0)
              SizedBox(
                width: size + 20,
                height: size + 20,
                child: CircularProgressIndicator(
                  value: widget.completed
                      ? 1.0
                      : (widget.progress > 0 ? widget.progress : 0.25),
                  strokeWidth: 6,
                  backgroundColor: Theme.of(context)
                      .colorScheme
                      .outline
                      .withValues(alpha: 0.4),
                  valueColor: AlwaysStoppedAnimation<Color>(baseColor),
                  strokeCap: StrokeCap.round,
                ),
              ),
            // 3D bottom lip
            Transform.translate(
              offset: const Offset(0, depth / 2),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  color: lipColor,
                  shape: BoxShape.circle,
                ),
              ),
            ),
            // Top face
            AnimatedContainer(
              duration: const Duration(milliseconds: 70),
              transform: Matrix4.translationValues(
                0,
                _pressed ? depth / 2 : -depth / 2,
                0,
              ),
              width: size,
              height: size,
              decoration: BoxDecoration(
                color: baseColor,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: baseColor.withValues(alpha: 0.28),
                    blurRadius: widget.isCurrent ? 14 : 6,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  // Subtle top specular highlight
                  Positioned(
                    top: 8,
                    left: 14,
                    child: Container(
                      width: 24,
                      height: 10,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                  Icon(
                    widget.completed ? Icons.workspace_premium : widget.icon,
                    color: Colors.white,
                    size: 34,
                  ),
                ],
              ),
            ),
            if (widget.badgeText != null)
              Positioned(
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: baseColor, width: 1.5),
                  ),
                  child: Text(
                    widget.badgeText!,
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: baseColor,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
