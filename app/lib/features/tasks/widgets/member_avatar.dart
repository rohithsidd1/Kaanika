import 'package:flutter/material.dart';

import '../../auth/auth_providers.dart';

class MemberAvatar extends StatelessWidget {
  const MemberAvatar({
    super.key,
    this.member,
    this.size = 24,
    this.showTooltip = true,
    this.borderColor,
  });
  final Member? member;
  final double size;
  final bool showTooltip;
  final Color? borderColor;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final border = borderColor == null
        ? null
        : Border.all(color: borderColor!, width: 2);

    if (member == null) {
      return Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: scheme.surfaceContainerHigh,
          border: border ?? Border.all(color: scheme.outlineVariant),
        ),
        alignment: Alignment.center,
        child: Icon(Icons.person_outline, size: size * 0.6, color: scheme.outline),
      );
    }
    final initial = (member!.name?.isNotEmpty == true
            ? member!.name![0]
            : member!.email[0])
        .toUpperCase();
    final color = colorForMember(member!.id);
    final widget = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: border,
      ),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.45,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    if (!showTooltip) return widget;
    return Tooltip(
      message: '${member!.displayName}\n${member!.email}',
      child: widget,
    );
  }

  static Color colorForMember(String id) {
    const palette = [
      Color(0xFF6366F1), // indigo
      Color(0xFFEC4899), // pink
      Color(0xFF10B981), // emerald
      Color(0xFFF59E0B), // amber
      Color(0xFF8B5CF6), // violet
      Color(0xFF06B6D4), // cyan
      Color(0xFFEF4444), // red
    ];
    final hash = id.codeUnits.fold<int>(0, (a, b) => a + b);
    return palette[hash % palette.length];
  }
}

/// Compact horizontal stack of overlapping avatars. Shows up to [maxVisible]
/// then a "+N" badge for the rest. Used on task cards where 1-4 people may
/// share a task.
class MemberAvatarStack extends StatelessWidget {
  const MemberAvatarStack({
    super.key,
    required this.members,
    this.size = 22,
    this.maxVisible = 3,
  });
  final List<Member?> members;
  final double size;
  final int maxVisible;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return MemberAvatar(size: size, member: null);
    }
    final scheme = Theme.of(context).colorScheme;
    final visible = members.take(maxVisible).toList();
    final extra = members.length - visible.length;
    final overlap = size * 0.38;
    final width = size +
        (visible.length - 1) * (size - overlap) +
        (extra > 0 ? (size - overlap) : 0);
    return SizedBox(
      height: size,
      width: width.clamp(size, double.infinity),
      child: Stack(
        children: [
          for (int i = 0; i < visible.length; i++)
            Positioned(
              left: i * (size - overlap),
              child: MemberAvatar(
                member: visible[i],
                size: size,
                borderColor: scheme.surfaceContainerHigh,
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visible.length * (size - overlap),
              child: Container(
                width: size,
                height: size,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surfaceContainerHighest,
                  border:
                      Border.all(color: scheme.surfaceContainerHigh, width: 2),
                ),
                alignment: Alignment.center,
                child: Text(
                  '+$extra',
                  style: TextStyle(
                    fontSize: size * 0.38,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
