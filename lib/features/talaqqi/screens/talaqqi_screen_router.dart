import 'package:flutter/material.dart';
import '../models/pdf_session_model.dart';
import 'halaqoh_talaqqi_screen.dart';
import 'private_talaqqi_screen.dart';

/// Router penentu tampilan kelas Talaqqi:
/// - Jika classType 'halaqoh' -> Mengarahkan ke HalaqohTalaqqiScreen (Kelompok s.d 10 santri, roster, antrean angkat tangan, spotlight).
/// - Jika classType 'private' -> Mengarahkan ke PrivateTalaqqiScreen (1-on-1 Ustadz & 1 Santri, 1-on-1 gating, dual focus).
class TalaqqiScreenRouter extends StatelessWidget {
  final String guruName;
  final String orgName;
  final String santriName;
  final String? orgId;
  final bool isGuru;
  final String classType;
  final String? halaqohTitle;
  final String? roomName;
  final List<SessionPdfItem>? initialPdfs;

  const TalaqqiScreenRouter({
    super.key,
    required this.guruName,
    required this.orgName,
    this.santriName = 'Santri',
    this.orgId,
    this.isGuru = true,
    this.classType = 'private',
    this.halaqohTitle,
    this.roomName,
    this.initialPdfs,
  });

  @override
  Widget build(BuildContext context) {
    final isHalaqoh = classType.trim().toLowerCase().contains('halaqoh') ||
        (halaqohTitle != null && halaqohTitle!.trim().toLowerCase().contains('halaqoh'));

    if (isHalaqoh) {
      return HalaqohTalaqqiScreen(
        guruName: guruName,
        orgName: orgName,
        santriName: santriName,
        orgId: orgId,
        isGuru: isGuru,
        classType: 'halaqoh',
        halaqohTitle: halaqohTitle ?? 'Kelas Halaqoh',
        roomName: roomName,
        initialPdfs: initialPdfs,
      );
    }

    return PrivateTalaqqiScreen(
      guruName: guruName,
      orgName: orgName,
      santriName: santriName,
      orgId: orgId,
      isGuru: isGuru,
      classType: 'private',
      halaqohTitle: halaqohTitle ?? 'Kelas Private',
      roomName: roomName,
      initialPdfs: initialPdfs,
    );
  }
}
