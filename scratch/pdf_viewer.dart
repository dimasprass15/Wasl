Widget _buildPdfViewerStage(BuildContext context) {
    final isLandscape = MediaQuery.of(context).orientation == Orientation.landscape;
    final bottomOffset = isLandscape ? 68.0 : (widget.isGuru ? 80.0 : 72.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(18),
      child: InteractivePdfViewer(
        bottomOffset: bottomOffset,
        pdfList: _sessionPdfs,
        activePdf: _activePdf,
        isTeacher: widget.isGuru,
        syncState: _pdfSyncState,
        strokes: _drawingStrokes,
        currentStroke: _currentDrawingStroke,
        laserData: _activeLaserData,
        currentTool: _activeAnnotationTool,
        selectedColor: _activeAnnotationColor,
        strokeWidth: 3.5,
        isDrawingActive: _isDrawingActive,
        canvasUpdateNotifier: _canvasUpdateNotifier,
        onPdfSwitched: _onPdfSwitched,
        onSyncStateChanged: _onPdfSyncStateChanged,
        onStrokeStart: _onStrokeStart,
        onStrokeUpdate: _onStrokeUpdate,
        onStrokeEnd: _onStrokeEnd,
        onStrokeErased: _onStrokeErased,
        onLaserPointerMoved: _onLaserMoved,
        onLaserPointerEnded: _onLaserEnded,
        onClosePdf: _closeMushafOrWhiteboard,
      ),
    );
  }
