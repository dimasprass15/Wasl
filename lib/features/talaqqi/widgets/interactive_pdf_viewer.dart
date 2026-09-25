import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import '../models/annotation_model.dart';
import '../models/pdf_session_model.dart';
import 'interactive_drawing_canvas.dart';

/// Widget Viewer PDF Interaktif dengan Lapisan Anotasi & Sinkronisasi Real-Time
class InteractivePdfViewer extends StatefulWidget {
  final List<SessionPdfItem> pdfList;
  final SessionPdfItem? activePdf;
  final bool isTeacher;
  final PdfSyncState syncState;
  final List<DrawingStroke> strokes;
  final DrawingStroke? currentStroke;
  final LaserPointerData? laserData;
  final AnnotationToolType currentTool;
  final Color selectedColor;
  final double strokeWidth;
  final bool isDrawingActive;
  final ValueNotifier<int>? canvasUpdateNotifier;
  final double? bottomOffset;

  // Callback dari Ustadz
  final ValueChanged<SessionPdfItem>? onPdfSwitched;
  final ValueChanged<PdfSyncState>? onSyncStateChanged;
  final ValueChanged<DrawingStroke>? onStrokeStart;
  final ValueChanged<DrawingStroke>? onStrokeUpdate;
  final ValueChanged<DrawingStroke>? onStrokeEnd;
  final ValueChanged<String>? onStrokeErased;
  final ValueChanged<LaserPointerData>? onLaserPointerMoved;
  final VoidCallback? onLaserPointerEnded;
  final VoidCallback? onClosePdf;

  const InteractivePdfViewer({
    super.key,
    required this.pdfList,
    required this.activePdf,
    required this.isTeacher,
    required this.syncState,
    required this.strokes,
    this.currentStroke,
    this.laserData,
    this.currentTool = AnnotationToolType.pen,
    this.selectedColor = const Color(0xFFF59E0B),
    this.strokeWidth = 3.5,
    this.isDrawingActive = true,
    this.canvasUpdateNotifier,
    this.bottomOffset,
    this.onPdfSwitched,
    this.onSyncStateChanged,
    this.onStrokeStart,
    this.onStrokeUpdate,
    this.onStrokeEnd,
    this.onStrokeErased,
    this.onLaserPointerMoved,
    this.onLaserPointerEnded,
    this.onClosePdf,
  });

  @override
  State<InteractivePdfViewer> createState() => _InteractivePdfViewerState();
}

class _InteractivePdfViewerState extends State<InteractivePdfViewer> {
  late PdfViewerController _pdfController;
  int _currentPage = 1;
  int _totalPages = 1;
  double? _baseZoom;

  int _lastSyncTime = 0;

  @override
  void initState() {
    super.initState();
    _pdfController = PdfViewerController();
    _pdfController.addListener(_onPdfControllerChanged);
    _currentPage = widget.syncState.currentPage;
  }

  @override
  void dispose() {
    _pdfController.removeListener(_onPdfControllerChanged);
    super.dispose();
  }

  void _onPdfControllerChanged() {
    if (!widget.isTeacher || !_pdfController.isReady) return;
    
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastSyncTime < 300) return; // 300ms throttle
    
    final currentZoom = _pdfController.currentZoom;
    final bZoom = _baseZoom ?? currentZoom;
    if (bZoom <= 0) return;
    
    final zoomScale = currentZoom / bZoom;
    final center = _pdfController.centerPosition;
    
    // Check if there's an actual change to prevent infinite loops
    if ((widget.syncState.zoomScale - zoomScale).abs() > 0.02 ||
        (widget.syncState.scrollRatioX - center.dx).abs() > 2.0 ||
        (widget.syncState.scrollRatioY - center.dy).abs() > 2.0) {
      _lastSyncTime = now;
      _notifySync(zoom: zoomScale, sx: center.dx, sy: center.dy);
    }
  }

  @override
  void didUpdateWidget(covariant InteractivePdfViewer oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Jika murid menerima update halaman atau zoom/scroll dari ustadz
    if (!widget.isTeacher) {
      if (widget.syncState.currentPage != oldWidget.syncState.currentPage) {
        if (_pdfController.isReady && _currentPage != widget.syncState.currentPage) {
          _pdfController.goToPage(pageNumber: widget.syncState.currentPage);
          setState(() {
            _currentPage = widget.syncState.currentPage;
          });
        }
      }
      if ((widget.syncState.zoomScale - oldWidget.syncState.zoomScale).abs() > 0.02 ||
          (widget.syncState.scrollRatioX - oldWidget.syncState.scrollRatioX).abs() > 2.0 ||
          (widget.syncState.scrollRatioY - oldWidget.syncState.scrollRatioY).abs() > 2.0) {
        if (_pdfController.isReady) {
          final bZoom = _baseZoom ?? _pdfController.currentZoom;
          final targetAbsoluteZoom = bZoom * widget.syncState.zoomScale;
          
          final targetCenter = (widget.syncState.scrollRatioX > 0 && widget.syncState.scrollRatioY > 0)
              ? Offset(widget.syncState.scrollRatioX, widget.syncState.scrollRatioY)
              : _pdfController.centerPosition;
              
          _pdfController.setZoom(
            targetCenter,
            targetAbsoluteZoom,
          );
        }
      }
    }
  }

  void _notifySync({int? page, double? zoom, double? sx, double? sy}) {
    if (!widget.isTeacher) return;
    final newState = widget.syncState.copyWith(
      activePdfId: widget.activePdf?.id,
      activePdfUrl: widget.activePdf?.publicUrl,
      activePdfName: widget.activePdf?.fileName,
      currentPage: page ?? _currentPage,
      totalPages: _totalPages,
      zoomScale: zoom ?? widget.syncState.zoomScale,
      scrollRatioX: sx ?? widget.syncState.scrollRatioX,
      scrollRatioY: sy ?? widget.syncState.scrollRatioY,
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
        children: [
          // 1. PDF Viewer Layer (Diisolasi GPU Cache agar hemat baterai & tidak re-render saat coret)
          Positioned.fill(
            child: RepaintBoundary(
              child: _buildPdfContent(pdf),
            ),
          ),

          // 2. Lapisan Anotasi Interaktif (Coretan & Laser terisolasi di layer GPU sendiri & Repaint Realtime)
          if (widget.canvasUpdateNotifier != null)
            Positioned.fill(
              child: ValueListenableBuilder<int>(
                valueListenable: widget.canvasUpdateNotifier!,
                builder: (context, _, __) {
                  return RepaintBoundary(
                    child: InteractiveDrawingCanvas(
                      strokes: widget.strokes,
                      currentStroke: widget.currentStroke,
                      laserData: widget.laserData,
                      isInteractive: widget.isTeacher && widget.isDrawingActive,
                      isVisible: true,
                      currentTool: widget.currentTool,
                      selectedColor: widget.selectedColor,
                      strokeWidth: widget.strokeWidth,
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
            )
          else if (widget.isDrawingActive || widget.strokes.isNotEmpty || widget.laserData != null)
            Positioned.fill(
              child: RepaintBoundary(
                child: InteractiveDrawingCanvas(
                  strokes: widget.strokes,
                  currentStroke: widget.currentStroke,
                  laserData: widget.laserData,
                  isInteractive: widget.isTeacher && widget.isDrawingActive,
                  isVisible: true,
                  currentTool: widget.currentTool,
                  selectedColor: widget.selectedColor,
                  strokeWidth: widget.strokeWidth,
                  onStrokeStart: widget.onStrokeStart,
                  onStrokeUpdate: widget.onStrokeUpdate,
                  onStrokeEnd: widget.onStrokeEnd,
                  onStrokeErased: widget.onStrokeErased,
                  onLaserPointerMoved: widget.onLaserPointerMoved,
                  onLaserPointerEnded: widget.onLaserPointerEnded,
                ),
              ),
            ),

          // 3. Header Bar / Top Status Bar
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

          // 4. Bottom Control Bar (Khusus Ustadz)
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
                          final bZoom = _baseZoom ?? 1.0;
                          final currentRel = _pdfController.currentZoom / bZoom;
                          final targetRel = (currentRel / 1.25).clamp(0.5, 5.0);
                          final targetAbs = bZoom * targetRel;
                          final center = _pdfController.centerPosition;
                          _pdfController.setZoom(center, targetAbs);
                          _notifySync(zoom: targetRel, sx: center.dx, sy: center.dy);
                        },
                      ),

                      // Zoom In
                      IconButton(
                        icon: const Icon(Icons.zoom_in, color: Colors.white, size: 20),
                        tooltip: 'Perbesar',
                        onPressed: () {
                          final bZoom = _baseZoom ?? 1.0;
                          final currentRel = _pdfController.currentZoom / bZoom;
                          final targetRel = (currentRel * 1.25).clamp(0.5, 5.0);
                          final targetAbs = bZoom * targetRel;
                          final center = _pdfController.centerPosition;
                          _pdfController.setZoom(center, targetAbs);
                          _notifySync(zoom: targetRel, sx: center.dx, sy: center.dy);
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
          onViewerReady: (document, controller) {
            setState(() {
              _totalPages = document.pages.length;
              _baseZoom = controller.currentZoom;
            });
            if (widget.isTeacher) {
              _notifySync(page: _currentPage);
            } else {
              if (widget.syncState.currentPage > 1) {
                controller.goToPage(pageNumber: widget.syncState.currentPage);
              }
              if (widget.syncState.zoomScale > 1.05 || widget.syncState.zoomScale < 0.95 || 
                  widget.syncState.scrollRatioX > 0) {
                final targetAbsoluteZoom = (_baseZoom ?? controller.currentZoom) * widget.syncState.zoomScale;
                final targetCenter = (widget.syncState.scrollRatioX > 0 && widget.syncState.scrollRatioY > 0)
                    ? Offset(widget.syncState.scrollRatioX, widget.syncState.scrollRatioY)
                    : controller.centerPosition;
                controller.setZoom(targetCenter, targetAbsoluteZoom);
              }
            }
          },
          onPageChanged: (page) {
            if (page != null && page != _currentPage) {
              setState(() => _currentPage = page);
              _notifySync(page: page);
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
          onViewerReady: (document, controller) {
            setState(() {
              _totalPages = document.pages.length;
              _baseZoom = controller.currentZoom;
            });
            if (widget.isTeacher) {
              _notifySync(page: _currentPage);
            } else {
              if (widget.syncState.currentPage > 1) {
                controller.goToPage(pageNumber: widget.syncState.currentPage);
              }
              if (widget.syncState.zoomScale > 1.05 || widget.syncState.zoomScale < 0.95 || 
                  widget.syncState.scrollRatioX > 0) {
                final targetAbsoluteZoom = (_baseZoom ?? controller.currentZoom) * widget.syncState.zoomScale;
                final targetCenter = (widget.syncState.scrollRatioX > 0 && widget.syncState.scrollRatioY > 0)
                    ? Offset(widget.syncState.scrollRatioX, widget.syncState.scrollRatioY)
                    : controller.centerPosition;
                controller.setZoom(targetCenter, targetAbsoluteZoom);
              }
            }
          },
          onPageChanged: (page) {
            if (page != null && page != _currentPage) {
              setState(() => _currentPage = page);
              _notifySync(page: page);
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
