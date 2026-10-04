Widget _buildNetworkStatusBanner() {
    IconData icon;
    Color bgColor;
    Color borderColor;
    String title;
    String? subtitle;

    if (_isLocalReconnecting) {
      icon = Icons.wifi_off_rounded;
      bgColor = const Color(0xFFDC2626);
      borderColor = const Color(0xFFEF4444);
      title = 'Koneksi Internet Anda Terganggu';
      subtitle = 'Mencoba menghubungkan kembali ke ruang kelas...';
    } else if (_isTeacherReconnecting) {
      icon = Icons.hourglass_top_rounded;
      bgColor = const Color(0xFFD97706);
      borderColor = const Color(0xFFF59E0B);
      title = 'Koneksi Ustadz Terputus ($_teacherDisconnectedSeconds dtk)';
      subtitle = 'Menunggu Ustadz menyambung kembali. Anda dapat tetap membaca mushaf.';
    } else if (_isTeacherTemporaryAway) {
      icon = Icons.pause_circle_outline_rounded;
      bgColor = const Color(0xFF0284C7);
      borderColor = const Color(0xFF38BDF8);
      title = 'Ustadz Sedang Keluar Sementara';
      subtitle = 'Sesi kelas tetap aktif. Anda dapat melanjutkan membaca / muraja\'ah.';
    } else {
      return const SizedBox.shrink();
    }
