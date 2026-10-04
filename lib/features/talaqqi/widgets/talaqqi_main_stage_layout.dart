import 'package:flutter/material.dart';
import '../../../core/utils/responsive.dart';

/// Layout utama untuk area panggung (Stage) yang menampilkan kamera video atau avatar peserta.
/// Menangani mode Solo (Satu orang fullscreen) dan mode Dual (Dua orang split screen),
/// serta mendukung rotasi Portrait dan Landscape secara responsif.
class TalaqqiMainStageLayout extends StatelessWidget {
  final Widget? teacherCard;
  final Widget? studentCard;
  final Widget? statusPillOverlay;

  const TalaqqiMainStageLayout({
    super.key,
    this.teacherCard,
    this.studentCard,
    this.statusPillOverlay,
  });

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final orientation = MediaQuery.of(context).orientation;
        final isLandscape = orientation == Orientation.landscape ||
            constraints.maxWidth > constraints.maxHeight;
        final isCompactLandscape = isLandscape && MediaQuery.of(context).size.height < 560;

        final isSolo = (teacherCard != null && studentCard == null) ||
            (studentCard != null && teacherCard == null);

        return Container(
          color: const Color(0xFF070B14),
          child: SafeArea(
            child: Padding(
              padding: EdgeInsets.only(
                top: isCompactLandscape ? 44 : 60,
                bottom: isCompactLandscape
                    ? 68
                    : context.responsiveValue<double>(mobile: 88, tablet: 96),
                left: context.responsiveValue<double>(mobile: 12, tablet: 20),
                right: context.responsiveValue<double>(mobile: 12, tablet: 20),
              ),
              child: isSolo
                  ? Stack(
                      children: [
                        // 1. Full Screen Participant Card
                        Positioned.fill(
                          child: teacherCard ?? studentCard!,
                        ),

                        // 2. Floating Waiting / Halaqoh Status Pill
                        if (statusPillOverlay != null)
                          Positioned(
                            top: 14,
                            right: 14,
                            child: statusPillOverlay!,
                          ),
                      ],
                    )
                  : (isLandscape
                      // Landscape: Dua Kartu Berdampingan (Kiri: Guru, Kanan: Santri)
                      ? Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (teacherCard != null) Expanded(child: teacherCard!),
                            if (teacherCard != null && studentCard != null) const SizedBox(width: 14),
                            if (studentCard != null) Expanded(child: studentCard!),
                          ],
                        )
                      // Portrait: Dua Kartu Bertingkat (Atas: Guru, Bawah: Santri)
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (teacherCard != null) Expanded(child: teacherCard!),
                            if (teacherCard != null && studentCard != null) const SizedBox(height: 12),
                            if (studentCard != null) Expanded(child: studentCard!),
                          ],
                        )),
            ),
          ),
        );
      },
    );
  }
}
