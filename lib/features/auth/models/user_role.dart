import 'package:flutter/material.dart';

enum UserRole {
  ustadz,
  santri,
}

extension UserRoleExtension on UserRole {
  String get title {
    switch (this) {
      case UserRole.ustadz:
        return 'Ustadz / Ustadzah';
      case UserRole.santri:
        return 'Santri';
    }
  }

  String get roleDescription {
    switch (this) {
      case UserRole.ustadz:
        return 'Pengajar Al-Qur\'an & Pembina Sesi Talaqqi';
      case UserRole.santri:
        return 'Pembelajar & Murid Al-Qur\'an';
    }
  }

  String get nameHint {
    switch (this) {
      case UserRole.ustadz:
        return 'Contoh: Ustadz Ahmad Fadhil';
      case UserRole.santri:
        return 'Contoh: Muhammad Farhan';
    }
  }

  IconData get icon {
    switch (this) {
      case UserRole.ustadz:
        return Icons.record_voice_over_outlined;
      case UserRole.santri:
        return Icons.school_outlined;
    }
  }
}
