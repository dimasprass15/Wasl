import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import '../models/annotation_model.dart';
import '../models/pdf_session_model.dart';
import 'interactive_drawing_canvas.dart';

/// Widget Viewer PDF Interaktif dengan Sinkronisasi Real-Time & Anotasi Presisi
/// Menggunakan pageOverlaysBuilder agar goresan terikat langsung ke koordinat halaman PDF.
/// Hal ini menjamin presisi 100% konsisten lintas device (HP, Tablet, Laptop),
/// serta tetap fluid (60+ FPS) karena pembaruan hanya melalui ValueListenableBuilder tanpa rebuild viewer.
class InteractivePdfViewer extends StatefulWidget {
  final List<SessionPdfItem> pdfList;
  final SessionPdfItem? activePdf;
  final bool isTeacher;
  final PdfSyncState syncState;
  final bool isDrawingActive;
  final double? bottomOffset;

  // Anotasi & Canvas
  final List<DrawingStroke> drawingStrokes;
  final DrawingStroke? currentDrawingStroke;
  final LaserPointerData? activeLaserData;
  final ValueNotifier<int>? canvasUpdateNotifier;
  final bool isStrokesVisible;
  final AnnotationToolType currentTool;
  final Color selectedColor;
  final double strokeWidth;

  // Callbacks Anotasi
  final ValueChanged<DrawingStroke>? onStrokeStart;
  final ValueChanged<DrawingStroke>? onStrokeUpdate;
  final ValueChanged<DrawingStroke>? onStrokeEnd;
  final ValueChanged<String>? onStrokeErased;
  final ValueChanged<LaserPointerData>? onLaserPointerMoved;
  final VoidCallback? onLaserPointerEnded;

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
    this.isDrawingActive = false,
    this.bottomOffset,
    this.drawingStrokes = const [],
    this.currentDrawingStroke,
    this.activeLaserData,
    this.canvasUpdateNotifier,
    this.isStrokesVisible = true,
    this.currentTool = AnnotationToolType.pen,
    this.selectedColor = const Color(0xFFF59E0B),
    this.strokeWidth = 3.5,
    this.onStrokeStart,
    this.onStrokeUpdate,
    this.onStrokeEnd,
    this.onStrokeErased,
    this.onLaserPointerMoved,
    this.onLaserPointerEnded,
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

  @override
  void initState() {
    super.initState();
    _pdfController = PdfViewerController();
    _currentPage = widget.syncState.currentPage;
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
    if (now - _lastPanBroadcastTime < 35) return;

    final center = _pdfController.centerPosition;
    final zoom = _pdfController.currentZoom;
    final page = _pdfController.pageNumber ?? _currentPage;

    _lastPanBroadcastTime = now;
    _notifySync(
      page: page,
      zoom: zoom,
      sx: center.dx,
      sy: center.dy,
    );
  }

  @override
  void didUpdateWidget(covariant InteractivePdfViewer oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Jika murid menerima update halaman atau zoom dari ustadz
    if (!widget.isTeacher && _pdfController.isReady) {
      _isApplyingRemoteSync = true;
      try {
        if (widget.syncState.currentPage != oldWidget.syncState.currentPage) {
          if (_currentPage != widget.syncState.currentPage) {
            _pdfController.goToPage(pageNumber: widget.syncState.currentPage);
            setState(() {
              _currentPage = widget.syncState.currentPage;
            });
            widget.onPageChanged?.call(widget.syncState.currentPage);
          }
        }

        final zoomChanged = (widget.syncState.zoomScale - oldWidget.syncState.zoomScale).abs() > 0.01;
        final panChanged = (widget.syncState.scrollRatioX - oldWidget.syncState.scrollRatioX).abs() > 0.5 ||
            (widget.syncState.scrollRatioY - oldWidget.syncState.scrollRatioY).abs() > 0.5;

        if (zoomChanged || panChanged) {
          final targetCenter = Offset(widget.syncState.scrollRatioX, widget.syncState.scrollRatioY);
          if (widget.syncState.scrollRatioX != 0 || widget.syncState.scrollRatioY != 0) {
            _pdfController.setZoom(
              targetCenter,
              widget.syncState.zoomScale,
            );
          } else {
            _pdfController.setZoom(
              _pdfController.centerPosition,
              widget.syncState.zoomScale,
            );
          }
        }
      } finally {
        _isApplyingRemoteSync = false;
      }
    }
  }

  void _notifySync({int? page, double? zoom, double? sx, double? sy}) {
    if (!widget.isTeacher) return;
    final center = _pdfController.isReady ? _pdfController.centerPosition : Offset.zero;
    final newState = widget.syncState.copyWith(
      activePdfId: widget.activePdf?.id,
      activePdfUrl: widget.activePdf?.publicUrl,
      activePdfName: widget.activePdf?.fileName,
      currentPage: page ?? _currentPage,
      totalPages: _totalPages,
      zoomScale: zoom ?? (_pdfController.isReady ? _pdfController.currentZoom : widget.syncState.zoomScale),
      scrollRatioX: sx ?? center.dx,
      scrollRatioY: sy ?? center.dy,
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
          // 1. PDF Viewer Layer (Native GPU-rendered Kitab/Modul PDF)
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

                // Mode Indicator untuk Santri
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
                          'Mengikuti Ustadz (Halaman $_currentPage)',
                          style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),

          // 3. Bottom Control Bar (Khusus Ustadz)
          if (widget.isTeacher)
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
                      // Prev Page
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

                      // Page Indicator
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

                      // Next Page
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

                      Container(
                        height: 20,
                        width: 1,
                        color: Colors.white24,
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                      ),

                      // Zoom Out
                      IconButton(
                        icon: const Icon(Icons.zoom_out, color: Colors.white70, size: 20),
                        tooltip: 'Perkecil',
                        onPressed: () {
                          final targetZoom = (_pdfController.currentZoom / 1.25).clamp(0.8, 3.5);
                          _pdfController.setZoom(_pdfController.centerPosition, targetZoom);
                          _notifySync(zoom: targetZoom);
                        },
                      ),

                      // Zoom In
                      IconButton(
                        icon: const Icon(Icons.zoom_in, color: Colors.white, size: 20),
                        tooltip: 'Perbesar',
                        onPressed: () {
                          final targetZoom = (_pdfController.currentZoom * 1.25).clamp(0.8, 3.5);
                          _pdfController.setZoom(_pdfController.centerPosition, targetZoom);
                          _notifySync(zoom: targetZoom);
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

  List<Widget> _buildPageOverlays(BuildContext context, Rect pageRect, PdfPage page, SessionPdfItem pdf) {
    if (widget.canvasUpdateNotifier == null) return const [];
    return [
      Positioned.fill(
        child: ValueListenableBuilder<int>(
          valueListenable: widget.canvasUpdateNotifier!,
          builder: (context, _, __) {
            final dynStrokes = widget.drawingStrokes
                .where((s) => s.pdfId == pdf.id && s.pageNumber == page.pageNumber)
                .toList();
            final dynCurStroke = (widget.currentDrawingStroke != null &&
                    widget.currentDrawingStroke!.pdfId == pdf.id &&
                    widget.currentDrawingStroke!.pageNumber == page.pageNumber)
                ? widget.currentDrawingStroke
                : null;
            final dynLaser = (widget.activeLaserData != null &&
                    widget.activeLaserData!.isActive &&
                    widget.activeLaserData!.pdfId == pdf.id &&
                    widget.activeLaserData!.pageNumber == page.pageNumber)
                ? widget.activeLaserData
                : null;

            return RepaintBoundary(
              child: InteractiveDrawingCanvas(
                strokes: dynStrokes,
                currentStroke: dynCurStroke,
                laserData: dynLaser,
                isInteractive: widget.isTeacher && widget.isDrawingActive,
                isVisible: widget.isStrokesVisible,
                currentTool: widget.currentTool,
                selectedColor: widget.selectedColor,
                strokeWidth: widget.strokeWidth,
                pageNumber: page.pageNumber,
                pdfId: pdf.id,
                referenceSize: pageRect.size,
                onStrokeStart: widget.onStrokeStart,
                onStrokeUpdate: widget.onStrokeUpdate,
                onStrokeEnd: widget.onStrokeEnd,
                onStrokeErased: widget.onStrokeErased,
                onLaserPointerMoved: widget.onLaserPointerMoved,
                onLaserPointerEnded: widget.onLaserPointerEnded,
              ),
            );
          },
        ),
      ),
    ];
  }

  Widget _buildPdfContent(SessionPdfItem pdf) {
    // Saat drawing aktif, matikan gesture scroll/zoom PDF agar tidak konflik dengan canvas
    final allowPdfGestures = !widget.isDrawingActive;

    if (pdf.localBytes != null && pdf.localBytes!.isNotEmpty) {
      return PdfViewer.data(
        pdf.localBytes!,
        key: ValueKey('pdf_data_${pdf.id}_${pdf.fileName}'),
        sourceName: pdf.fileName,
        controller: _pdfController,
        params: PdfViewerParams(
          enableTextSelection: false,
          panEnabled: allowPdfGestures,
          scaleEnabled: allowPdfGestures,
          maxScale: 3.5,
          minScale: 0.8,
          pageOverlaysBuilder: (context, pageRect, page) =>
              _buildPageOverlays(context, pageRect, page, pdf),
          onViewerReady: (document, controller) {
            setState(() {
              _totalPages = document.pages.length;
            });
            // Beritahu parent halaman aktif saat PDF pertama terbuka
            // agar _pdfCurrentPage di parent langsung sinkron
            widget.onPageChanged?.call(_currentPage);
            if (widget.isTeacher) {
              _notifySync(page: _currentPage);
            } else {
              if (widget.syncState.currentPage > 1) {
                controller.goToPage(pageNumber: widget.syncState.currentPage);
              }
              if (widget.syncState.zoomScale > 1.05 || widget.syncState.zoomScale < 0.95) {
                controller.setZoom(controller.centerPosition, widget.syncState.zoomScale);
              }
            }
          },
          onPageChanged: (page) {
            if (page != null && page != _currentPage) {
              setState(() => _currentPage = page);
              _notifySync(page: page);
              widget.onPageChanged?.call(page);
            }
          },
        ),
      );
    }

    if (pdf.publicUrl.isNotEmpty) {
      return PdfViewer.uri(
        Uri.parse(pdf.publicUrl),
        key: ValueKey('pdf_uri_${pdf.id}_${pdf.publicUrl}'),
        controller: _pdfController,
        params: PdfViewerParams(
          enableTextSelection: false,
          panEnabled: allowPdfGestures,
          scaleEnabled: allowPdfGestures,
          maxScale: 3.5,
          minScale: 0.8,
          pageOverlaysBuilder: (context, pageRect, page) =>
              _buildPageOverlays(context, pageRect, page, pdf),
          onViewerReady: (document, controller) {
            setState(() {
              _totalPages = document.pages.length;
            });
            // Beritahu parent halaman aktif saat PDF pertama terbuka
            widget.onPageChanged?.call(_currentPage);
            if (widget.isTeacher) {
              _notifySync(page: _currentPage);
            } else {
              if (widget.syncState.currentPage > 1) {
                controller.goToPage(pageNumber: widget.syncState.currentPage);
              }
              if (widget.syncState.zoomScale > 1.05 || widget.syncState.zoomScale < 0.95) {
                controller.setZoom(controller.centerPosition, widget.syncState.zoomScale);
              }
            }
          },
          onPageChanged: (page) {
            if (page != null && page != _currentPage) {
              setState(() => _currentPage = page);
              _notifySync(page: page);
              widget.onPageChanged?.call(page);
            }
          },
        ),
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
