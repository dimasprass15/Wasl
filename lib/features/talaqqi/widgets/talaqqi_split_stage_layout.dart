import 'package:flutter/material.dart';

/// Layout utama untuk Split Stage (Sebelah Kiri/Atas: Kamera Peserta, Sebelah Kanan/Bawah: Kanvas / PDF / Mushaf).
/// Mendukung mode Portrait dan Landscape secara responsif.
class TalaqqiSplitStageLayout extends StatelessWidget {
  final Widget participantCardsPortrait;
  final Widget participantCardsLandscape;
  final Widget? subHeader;
  final Widget canvasContent;
  final Widget? topOverlay;
  final Widget? bottomFloatingOverlay;

  const TalaqqiSplitStageLayout({
    super.key,
    required this.participantCardsPortrait,
    required this.participantCardsLandscape,
    this.subHeader,
    required this.canvasContent,
    this.topOverlay,
    this.bottomFloatingOverlay,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final orientation = MediaQuery.of(context).orientation;
        final isLandscape = orientation == Orientation.landscape ||
            constraints.maxWidth > constraints.maxHeight;

        return Stack(
          fit: StackFit.expand,
          children: [
            // 1. Stage Konten Utama
            if (isLandscape)
              _buildLandscape(context, constraints)
            else
              _buildPortrait(context, constraints),

            // 2. Overlay Atas (Misal: Banner Mode Coret)
            if (topOverlay != null)
              Positioned(
                top: 56,
                left: 16,
                right: 16,
                child: Center(child: topOverlay!),
              ),

            // 3. Overlay Mengambang Bawah (Misal: Annotation Toolbar / Badge)
            if (bottomFloatingOverlay != null)
              Positioned(
                bottom: (isLandscape && MediaQuery.of(context).size.height < 560)
                    ? 58
                    : (constraints.maxWidth < 520 ? 82 : 88),
                right: 14,
                child: bottomFloatingOverlay!,
              ),
          ],
        );
      },
    );
  }

  Widget _buildLandscape(BuildContext context, BoxConstraints constraints) {
    final isCompactLandscape = MediaQuery.of(context).size.height < 560;
    final cameraPanelWidth = (constraints.maxWidth * 0.30).clamp(200.0, 320.0);

    return Container(
      color: const Color(0xFF070B14),
      child: SafeArea(
        child: Padding(
          padding: EdgeInsets.only(
            top: isCompactLandscape ? 44 : 56,
            bottom: isCompactLandscape ? 68 : 84, // Spacing for bottom control dock
            left: 14,
            right: 14,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Kiri: Kartu Peserta
              SizedBox(
                width: cameraPanelWidth,
                child: participantCardsLandscape,
              ),

              const SizedBox(width: 14),

              // Kanan: Sub-header + Kanvas
              Expanded(
                child: Column(
                  children: [
                    if (subHeader != null)
                      Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 680),
                          child: subHeader!,
                        ),
                      ),
                    if (subHeader != null) const SizedBox(height: 8),
                    Expanded(
                      child: canvasContent,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPortrait(BuildContext context, BoxConstraints constraints) {
    return Container(
      color: const Color(0xFF070B14),
      child: SafeArea(
        child: Column(
          children: [
            const SizedBox(height: 52),

            // Atas: Kartu Peserta
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              child: SizedBox(
                height: 112,
                child: participantCardsPortrait,
              ),
            ),

            if (subHeader != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 680),
                    child: subHeader!,
                  ),
                ),
              ),

            // Bawah: Kanvas
            Expanded(
              child: canvasContent,
            ),
          ],
        ),
      ),
    );
  }
}
