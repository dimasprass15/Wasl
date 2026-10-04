Widget _buildUniformControlButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required Color activeColor,
    LinearGradient? activeGradient,
    required VoidCallback onTap,
    double? height,
  }) {
    final isCompactLandscape = MediaQuery.of(context).orientation == Orientation.landscape &&
        MediaQuery.of(context).size.height < 560;
    final buttonHeight = height ?? (isCompactLandscape ? 42.0 : 48.0);
    final iconSize = isCompactLandscape ? 16.0 : 18.0;
    final fontSize = isCompactLandscape ? 8.5 : 9.5;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          height: buttonHeight,
          decoration: BoxDecoration(
            gradient: isActive ? activeGradient : null,
            color: isActive
                ? null
                : Colors.white.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isActive
                  ? activeColor.withValues(alpha: 0.45)
                  : Colors.white.withValues(alpha: 0.12),
              width: 1.1,
            ),
            boxShadow: isActive
                ? [
                    BoxShadow(
                      color: activeColor.withValues(alpha: 0.3),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : null,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: iconSize,
                color: isActive ? Colors.white : Colors.white70,
              ),
              const SizedBox(height: 2),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: fontSize,
                      fontWeight: FontWeight.w700,
                      color: isActive ? Colors.white : Colors.white70,
                    ),
                    maxLines: 1,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }