import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

/// Card opsi alat ajar di teaching tools bottom sheet (Mushaf, Whiteboard, PDF).
class ToolOptionCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final bool isActive;
  final VoidCallback onTap;
  final bool isDisabled;
  final bool isDestructive;

  const ToolOptionCard({
    super.key,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.isActive,
    required this.onTap,
    this.isDisabled = false,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: isDisabled ? null : onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isActive
                ? iconColor.withValues(alpha: 0.15)
                : (isDestructive
                    ? const Color(0xFFF43F5E).withValues(alpha: 0.1)
                    : Colors.white.withValues(alpha: 0.05)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? iconColor.withValues(alpha: 0.6)
                  : (isDestructive
                      ? const Color(0xFFF43F5E).withValues(alpha: 0.4)
                      : Colors.white.withValues(alpha: 0.1)),
              width: isActive ? 1.4 : 1.0,
            ),
          ),
          child: Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: (isDisabled ? Colors.white24 : iconColor).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  icon,
                  color: isDisabled ? Colors.white38 : iconColor,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: GoogleFonts.plusJakartaSans(
                        color: isDisabled
                            ? Colors.white38
                            : (isDestructive ? const Color(0xFFFDA4AF) : Colors.white),
                        fontSize: 13.5,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: GoogleFonts.plusJakartaSans(
                        color: isDisabled ? Colors.white24 : Colors.white60,
                        fontSize: 11,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              if (isActive)
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: iconColor,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, color: Colors.white, size: 13),
                )
              else if (!isDisabled)
                const Icon(Icons.chevron_right_rounded, color: Colors.white38, size: 18),
            ],
          ),
        ),
      ),
    );
  }
}
