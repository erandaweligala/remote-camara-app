import 'package:material_ui/material_ui.dart';

import '../models/capability.dart';
import 'fs_theme.dart';

/// The blue header used at the top of main screens.
class FsBlueHeader extends StatelessWidget {
  const FsBlueHeader({super.key, required this.title, this.subtitle, this.trailing, this.child});

  final String title;
  final String? subtitle;
  final Widget? trailing;

  /// Optional extra content below the title (e.g. status pills).
  final Widget? child;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        color: FsColors.blue,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(20, MediaQuery.paddingOf(context).top + 16, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    title,
                    style: text.headlineSmall?.copyWith(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 4),
            Text(subtitle!, style: text.bodyMedium?.copyWith(color: Colors.white)),
          ],
          if (child != null) ...[const SizedBox(height: 16), child!],
        ],
      ),
    );
  }
}

/// White rounded card with an optional section title.
class FsCard extends StatelessWidget {
  const FsCard({super.key, this.title, required this.child, this.padding = const EdgeInsets.all(16), this.onTap});

  final String? title;
  final Widget child;
  final EdgeInsets padding;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            Semantics(
              header: true,
              child: Text(
                title!,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
            const SizedBox(height: 12),
          ],
          child,
        ],
      ),
    );
    return Card(
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? content : InkWell(onTap: onTap, child: content),
    );
  }
}

/// Small coloured label, e.g. "Active", "Offline".
class FsStatusPill extends StatelessWidget {
  const FsStatusPill({super.key, required this.label, required this.color, this.onDark = false});

  final String label;
  final Color color;

  /// Use on the blue header: white pill with coloured text.
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: onDark ? Colors.white : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }
}

class CapabilityStateChip extends StatelessWidget {
  const CapabilityStateChip({super.key, required this.state});

  final CapabilityState state;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      CapabilityState.available => FsColors.success,
      CapabilityState.permissionRequired => FsColors.warning,
      CapabilityState.unsupported => FsColors.muted,
      CapabilityState.offline => FsColors.danger,
      CapabilityState.pausedByChild => FsColors.warning,
    };
    return FsStatusPill(label: state.label, color: color);
  }
}

class FsLoadingView extends StatelessWidget {
  const FsLoadingView({super.key, this.message});

  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(),
          if (message != null) ...[const SizedBox(height: 12), Text(message!)],
        ],
      ),
    );
  }
}

class FsErrorView extends StatelessWidget {
  const FsErrorView({super.key, required this.message, this.onRetry, this.retryLabel = 'Try again'});

  final String message;
  final VoidCallback? onRetry;
  final String retryLabel;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline, size: 40, color: FsColors.danger),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onRetry, child: Text(retryLabel)),
            ],
          ],
        ),
      ),
    );
  }
}

class FsEmptyView extends StatelessWidget {
  const FsEmptyView({super.key, required this.icon, required this.title, required this.message, this.action});

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 48, color: FsColors.blue),
          const SizedBox(height: 12),
          Text(title, style: text.titleMedium, textAlign: TextAlign.center),
          const SizedBox(height: 4),
          Text(
            message,
            style: text.bodyMedium?.copyWith(color: FsColors.muted),
            textAlign: TextAlign.center,
          ),
          if (action != null) ...[const SizedBox(height: 16), action!],
        ],
      ),
    );
  }
}

/// Label/value row used inside cards.
class FsInfoRow extends StatelessWidget {
  const FsInfoRow({super.key, required this.label, required this.value, this.icon});

  final String label;
  final String value;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          if (icon != null) ...[Icon(icon, size: 20, color: FsColors.muted), const SizedBox(width: 12)],
          Expanded(
            child: Text(label, style: const TextStyle(color: FsColors.muted)),
          ),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w500),
            ),
          ),
        ],
      ),
    );
  }
}
