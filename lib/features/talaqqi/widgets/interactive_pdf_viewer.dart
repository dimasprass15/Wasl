import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import '../models/pdf_session_model.dart';

/// Widget Viewer PDF Interaktif dengan Sinkronisasi Real-Time Bersih, Presisi & Ringan
/// Fokus pada ketajaman render presisi untuk semua ukuran layar (HP, Tablet, Laptop),
/// kontrol zoom in/out interaktif untuk Guru & Murid, navigasi halaman cepat,
/// dan auto-sync zoom serta halaman guru ↔ santri secara real-time.
class InteractivePdfViewer extends StatefulWidget {
  final List<SessionPdfItem> pdfList;
  final SessionPdfItem? activePdf;
  final bool isTeacher;
  final PdfSyncState syncState;
  final double? bottomOffset;

  // Callback dari Ustadz
  final ValueChanged<SessionPdfItem>? onPdfSwitched;
  final ValueChanged<PdfSyncState>? onSyncStateChanged;
  final ValueChanged<int>? onPageChanged;
  final VoidCallback? onClosePdf;

  const InteractivePdfViewer({
    super.key,
    required this.pdfList,
    required this.activePdf,
    required this.isTeacher,
    required this.syncState,
    this.bottomOffset,
    this.onPdfSwitched,
    this.onSyncStateChanged,
    this.onPageChanged,
    this.onClosePdf,
  });

  @override
  State<InteractivePdfViewer> createState() => _InteractivePdfViewerState();
}

class _InteractivePdfViewerState extends State<InteractivePdfViewer> {
  late PdfViewerController _pdfController;
  int _currentPage = 1;
  int _totalPages = 1;
  int _lastPanBroadcastTime = 0;
  bool _isApplyingRemoteSync = false;

  // Track zoom level locally untuk ditampilkan di tombol & untuk sync
  double _currentZoom = 1.0;

  @override
  void initState() {
    super.initState();
    _pdfController = PdfViewerController();
    _currentPage = widget.syncState.currentPage;
    _currentZoom = widget.syncState.zoomScale > 0.5 ? widget.syncState.zoomScale : 1.0;
    // Guru: dengarkan perubahan posisi/zoom untuk sync ke murid
    if (widget.isTeacher) {
      _pdfController.addListener(_onTeacherPdfMoved);
    }
  }

  @override
  void dispose() {
    if (widget.isTeacher) {
      _pdfController.removeListener(_onTeacherPdfMoved);
    }
    super.dispose();
  }

  void _onTeacherPdfMoved() {
    if (!widget.isTeacher || _isApplyingRemoteSync || !_pdfController.isReady) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastPanBroadcastTime < 100) return; // Throttle 100ms (lebih responsif dari 150ms)

    final page = _pdfController.pageNumber ?? _currentPage;
    final zoom = _pdfController.currentZoom;
    final pageChanged = page != _currentPage;
    // Turunkan threshold zoom agar lebih responsif (dari 0.05 ke 0.02)
    final zoomChanged = (zoom - _currentZoom).abs() > 0.02;

    if (pageChanged || zoomChanged) {
      _lastPanBroadcastTime = now;
      if (pageChanged) {
        setState(() => _currentPage = page);
        widget.onPageChanged?.call(page);
      }
      if (zoomChanged) {
        setState(() => _currentZoom = zoom);
      }
      _notifySync(page: page, zoom: zoom);
    }
  }

  @override
  void didUpdateWidget(covariant InteractivePdfViewer oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Jika murid menerima update halaman atau zoom dari ustadz
    if (!widget.isTeacher && _pdfController.isReady) {
      final newSyncState = widget.syncState;
      final oldSyncState = oldWidget.syncState;

      final pageChanged = newSyncState.currentPage != oldSyncState.currentPage ||
          _currentPage != newSyncState.currentPage;

      // Turunkan threshold zoom dari 0.03 ke 0.01 agar lebih presisi
      final remoteZoomDiff = (newSyncState.zoomScale - oldSyncState.zoomScale).abs();
      final currentZoomDiff = (newSyncState.zoomScale - _pdfController.currentZoom).abs();
      final zoomChanged = remoteZoomDiff > 0.01 && currentZoomDiff > 0.01;

      if (pageChanged || zoomChanged) {
        // Gunakan microtask agar setZoom/goToPage terjadi setelah frame ini selesai,
        // mencegah race condition dengan controller listener guru yang masih aktif.
        Future.microtask(() {
          if (!mounted || !_pdfController.isReady) return;
          _isApplyingRemoteSync = true;

          if (pageChanged) {
            _pdfController.goToPage(pageNumber: newSyncState.currentPage);
            if (mounted) {
              setState(() => _currentPage = newSyncState.currentPage);
            }
            widget.onPageChanged?.call(newSyncState.currentPage);
          }

          if (zoomChanged && newSyncState.zoomScale >= 0.5) {
            _pdfController.setZoom(_pdfController.centerPosition, newSyncState.zoomScale);
            if (mounted) {
              setState(() => _currentZoom = newSyncState.zoomScale);
            }
          }

          // Reset flag setelah delay kecil agar controller listener tidak langsung terpicu
          Future.delayed(const Duration(milliseconds: 80), () {
            _isApplyingRemoteSync = false;
          });
        });
      }
    }
  }

  void _notifySync({int? page, double? zoom}) {
    if (!widget.isTeacher) return;
    final newState = widget.syncState.copyWith(
      activePdfId: widget.activePdf?.id,
      activePdfUrl: widget.activePdf?.publicUrl,
      activePdfName: widget.activePdf?.fileName,
      currentPage: page ?? _currentPage,
      totalPages: _totalPages,
      zoomScale: zoom ?? _pdfController.currentZoom,
      timestamp: DateTime.now().millisecondsSinceEpoch,
    );
    widget.onSyncStateChanged?.call(newState);
  }

  void _showKitabSelectionModal() {
    if (widget.pdfList.length <= 1) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1E293B),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.menu_book_rounded, color: Color(0xFF38BDF8), size: 24),
                    const SizedBox(width: 10),
                    const Text(
                      'Pilih Kitab / Modul Sesi Ini',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white70),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                ...widget.pdfList.map((pdf) {
                  final isSelected = widget.activePdf?.id == pdf.id;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    decoration: BoxDecoration(
                      color: isSelected ? const Color(0xFF0F766E).withValues(alpha: 0.3) : const Color(0xFF334155),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected ? const Color(0xFF2DD4BF) : Colors.transparent,
                        width: 1.5,
                      ),
                    ),
                    child: ListTile(
                      leading: Icon(
                        Icons.picture_as_pdf_rounded,
                        color: isSelected ? const Color(0xFF2DD4BF) : Colors.redAccent,
                        size: 30,
                      ),
                      title: Text(
                        pdf.fileName,
                        style: TextStyle(
                          color: Colors.white,
                          fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                          fontSize: 14,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        pdf.formattedSize,
                        style: const TextStyle(color: Colors.white60, fontSize: 12),
                      ),
                      trailing: isSelected
                          ? const Icon(Icons.check_circle_rounded, color: Color(0xFF2DD4BF))
                          : const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white38, size: 16),
                      onTap: () {
                        Navigator.pop(ctx);
                        if (!isSelected) {
                          widget.onPdfSwitched?.call(pdf);
                        }
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final pdf = widget.activePdf;

    if (pdf == null) {
      return Container(
        color: const Color(0xFF0F172A),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.picture_as_pdf_outlined, color: Colors.white30, size: 64),
              const SizedBox(height: 12),
              const Text(
                'Tidak ada file PDF aktif dalam sesi ini.',
                style: TextStyle(color: Colors.white70, fontSize: 14),
              ),
              if (widget.isTeacher && widget.pdfList.isNotEmpty) ...[
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF0D9488),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => widget.onPdfSwitched?.call(widget.pdfList.first),
                  icon: const Icon(Icons.open_in_browser),
                  label: const Text('Buka Kitab Pertama'),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return Container(
      color: const Color(0xFF0F172A),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // 1. PDF Viewer Layer (Clean Native GPU-rendered PDF dengan presisi tinggi)
          Positioned.fill(
            child: _buildPdfContent(pdf),
          ),

          // 2. Header Bar / Top Status Bar
          Positioned(
            top: 12,
            left: 12,
            right: 12,
            child: Row(
              children: [
                // Info Kitab + Switcher Button jika > 1 PDF
                GestureDetector(
                  onTap: widget.isTeacher && widget.pdfList.length > 1 ? _showKitabSelectionModal : null,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF1E293B).withValues(alpha: 0.9),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: widget.pdfList.length > 1 ? const Color(0xFF38BDF8) : Colors.white24,
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.3),
                          blurRadius: 8,
                          offset: const Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.picture_as_pdf, color: Colors.redAccent, size: 16),
                        const SizedBox(width: 8),
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 160),
                          child: Text(
                            pdf.fileName,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (widget.isTeacher && widget.pdfList.length > 1) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF0284C7),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              children: [
                                Text('Ganti', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                                SizedBox(width: 2),
                                Icon(Icons.keyboard_arrow_down, color: Colors.white, size: 12),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

                const Spacer(),

                // Mode Indicator untuk Santri — menampilkan halaman aktif yang di-sync
                if (!widget.isTeacher)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0D9488).withValues(alpha: 0.85),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 14),
                        const SizedBox(width: 4),
                        Text(
                          'Mengikuti Ustadz (Hal $_currentPage)',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // 3. Bottom Control Bar — Tersedia untuk Guru DAN Murid
          // Guru: navigasi halaman + zoom (di-sync ke murid)
          // Murid: zoom lokal saja (tidak di-sync, tidak mengontrol halaman)
          Positioned(
            bottom: widget.bottomOffset ??
                (MediaQuery.of(context).orientation == Orientation.landscape ? 68.0 : 80.0),
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E293B).withValues(alpha: 0.95),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: Colors.white24, width: 1),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.4),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (widget.isTeacher) ...[
                      // Prev Page (Guru only)
                      IconButton(
                        icon: const Icon(Icons.arrow_back_ios_rounded, color: Colors.white, size: 18),
                        tooltip: 'Halaman Sebelumnya',
                        onPressed: _currentPage > 1
                            ? () {
                                final target = _currentPage - 1;
                                _pdfController.goToPage(pageNumber: target);
                                setState(() => _currentPage = target);
                                _notifySync(page: target);
                                widget.onPageChanged?.call(target);
                              }
                            : null,
                      ),

                      // Page Indicator (Guru)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Text(
                          '$_currentPage / $_totalPages',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),

                      // Next Page (Guru only)
                      IconButton(
                        icon: const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 18),
                        tooltip: 'Halaman Selanjutnya',
                        onPressed: _currentPage < _totalPages
                            ? () {
                                final target = _currentPage + 1;
                                _pdfController.goToPage(pageNumber: target);
                                setState(() => _currentPage = target);
                                _notifySync(page: target);
                                widget.onPageChanged?.call(target);
                              }
                            : null,
                      ),
                    ] else ...[
                      // Santri: Page Indicator (read-only, mengikuti guru)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.menu_book_rounded, color: Color(0xFF38BDF8), size: 16),
                            const SizedBox(width: 6),
                            Text(
                              'Hal $_currentPage / $_totalPages',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    Container(
                      height: 20,
                      width: 1,
                      color: Colors.white24,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                    ),

                    // Zoom Out — Tersedia untuk Guru & Murid
                    // Guru: zoom disync ke murid via _notifySync
                    // Murid: zoom lokal saja (hanya mempengaruhi tampilan layar sendiri)
                    IconButton(
                      icon: const Icon(Icons.zoom_out, color: Colors.white70, size: 20),
                      tooltip: widget.isTeacher ? 'Perkecil (Sync ke Murid)' : 'Perkecil (Lokal)',
                      onPressed: () {
                        if (!_pdfController.isReady) return;
                        final targetZoom = (_pdfController.currentZoom / 1.25).clamp(0.5, 5.0);
                        _pdfController.setZoom(_pdfController.centerPosition, targetZoom);
                        setState(() => _currentZoom = targetZoom);
                        if (widget.isTeacher) {
                          _notifySync(zoom: targetZoom);
                        }
                      },
                    ),

                    // Zoom In — Tersedia untuk Guru & Murid
                    IconButton(
                      icon: const Icon(Icons.zoom_in, color: Colors.white, size: 20),
                      tooltip: widget.isTeacher ? 'Perbesar (Sync ke Murid)' : 'Perbesar (Lokal)',
                      onPressed: () {
                        if (!_pdfController.isReady) return;
                        final targetZoom = (_pdfController.currentZoom * 1.25).clamp(0.5, 5.0);
                        _pdfController.setZoom(_pdfController.centerPosition, targetZoom);
                        setState(() => _currentZoom = targetZoom);
                        if (widget.isTeacher) {
                          _notifySync(zoom: targetZoom);
                        }
                      },
                    ),

                    // Reset Zoom — Tersedia untuk Guru & Murid
                    IconButton(
                      icon: const Icon(Icons.restart_alt_rounded, color: Colors.white70, size: 19),
                      tooltip: 'Pas Layar (Reset Zoom)',
                      onPressed: () {
                        if (!_pdfController.isReady) return;
                        _pdfController.setZoom(_pdfController.centerPosition, 1.0);
                        setState(() => _currentZoom = 1.0);
                        if (widget.isTeacher) {
                          _notifySync(zoom: 1.0);
                        }
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPdfContent(SessionPdfItem pdf) {
    // PdfViewerParams presisi tinggi — konsisten di HP, Tablet, dan Laptop.
    // Kunci utama:
    // - panEnabled & scaleEnabled: interaksi normal
    // - maxScale 8.0: zoom lebih dalam untuk detail teks kecil
    // - margin 0: tidak ada celah antar halaman yang menyebabkan offset
    // - enableTextSelection false: lebih ringan (tidak perlu hit-test teks)
    // - backgroundColor: latar belakang konsisten di semua platform
    final commonParams = PdfViewerParams(
      enableTextSelection: false,
      panEnabled: true,
      scaleEnabled: true,
      maxScale: 8.0,
      minScale: 0.3,
      margin: 0.0,
      backgroundColor: const Color(0xFF0F172A),
      onViewerReady: (document, controller) {
        if (!mounted) return;
        setState(() {
          _totalPages = document.pages.length;
        });
        widget.onPageChanged?.call(_currentPage);
        if (widget.isTeacher) {
          // Guru: broadcast state awal PDF setelah viewer siap
          _notifySync(page: _currentPage, zoom: controller.currentZoom);
        } else {
          // Murid: apply halaman & zoom dari sync state guru setelah PDF siap
          if (widget.syncState.currentPage > 1) {
            Future.microtask(() {
              if (mounted && controller.isReady) {
                controller.goToPage(pageNumber: widget.syncState.currentPage);
                setState(() => _currentPage = widget.syncState.currentPage);
              }
            });
          }
          final syncZoom = widget.syncState.zoomScale;
          if (syncZoom > 0.5 && (syncZoom - 1.0).abs() > 0.05) {
            Future.microtask(() {
              if (mounted && controller.isReady) {
                controller.setZoom(controller.centerPosition, syncZoom);
                setState(() => _currentZoom = syncZoom);
              }
            });
          }
        }
      },
      onPageChanged: (page) {
        if (page != null && page != _currentPage) {
          setState(() => _currentPage = page);
          if (widget.isTeacher) {
            _notifySync(page: page);
          }
          widget.onPageChanged?.call(page);
        }
      },
    );

    if (pdf.localBytes != null && pdf.localBytes!.isNotEmpty) {
      return PdfViewer.data(
        pdf.localBytes!,
        key: ValueKey('pdf_data_${pdf.id}_${pdf.fileName}'),
        sourceName: pdf.fileName,
        controller: _pdfController,
        params: commonParams,
      );
    }

    if (pdf.publicUrl.isNotEmpty) {
      return PdfViewer.uri(
        Uri.parse(pdf.publicUrl),
        key: ValueKey('pdf_uri_${pdf.id}_${pdf.publicUrl}'),
        controller: _pdfController,
        params: commonParams,
      );
    }

    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const CircularProgressIndicator(color: Color(0xFF0D9488)),
          const SizedBox(height: 12),
          Text(
            'Memuat ${pdf.fileName}...',
            style: const TextStyle(color: Colors.white70, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
