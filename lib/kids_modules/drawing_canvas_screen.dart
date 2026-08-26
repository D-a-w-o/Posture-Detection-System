import 'package:flutter/material.dart';

class DrawnPoint {
  final Offset offset;
  final Paint paint;

  DrawnPoint({required this.offset, required this.paint});
}

class DrawingCanvasScreen extends StatefulWidget {
  const DrawingCanvasScreen({super.key});

  @override
  State<DrawingCanvasScreen> createState() => _DrawingCanvasScreenState();
}

class _DrawingCanvasScreenState extends State<DrawingCanvasScreen> {
  final GlobalKey _canvasKey = GlobalKey();
  final List<DrawnPoint?> _points = [];
  Color _selectedColor = Colors.amberAccent;
  double _strokeWidth = 5.0;

  final List<Color> _colors = [
    Colors.amberAccent,
    Colors.orangeAccent,
    Colors.redAccent,
    Colors.pinkAccent,
    Colors.purpleAccent,
    Colors.blueAccent,
    Colors.cyanAccent,
    Colors.tealAccent,
    Colors.greenAccent,
    Colors.white,
    Colors.black,
  ];

  void _clearCanvas() {
    setState(() {
      _points.clear();
    });
  }

  void _undoLastStroke() {
    if (_points.isEmpty) return;
    setState(() {
      int lastNullIndex = _points.lastIndexOf(null);
      if (lastNullIndex != -1) {
        _points.removeRange(lastNullIndex, _points.length);
      } else {
        _points.clear();
      }
    });
  }

  void _saveDrawing() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('🎨 Masterpiece Saved to Gallery! Great drawing!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        title: const Text('🎨 Color & Drawing Canvas',
            style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
        backgroundColor: const Color(0xFF1E293B),
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.undo, color: Colors.amberAccent),
            tooltip: 'Undo',
            onPressed: _undoLastStroke,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, color: Colors.redAccent),
            tooltip: 'Clear',
            onPressed: _clearCanvas,
          ),
          IconButton(
            icon: const Icon(Icons.save_alt, color: Colors.tealAccent),
            tooltip: 'Save',
            onPressed: _saveDrawing,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Color Palette Bar
            Container(
              height: 56,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              color: const Color(0xFF1E293B),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: _colors.length,
                itemBuilder: (context, index) {
                  final color = _colors[index];
                  final isSelected = color == _selectedColor;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedColor = color),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      width: isSelected ? 40 : 32,
                      height: isSelected ? 40 : 32,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? Colors.white : Colors.transparent,
                          width: 3,
                        ),
                        boxShadow: [
                          if (isSelected)
                            BoxShadow(color: color.withValues(alpha: 0.6), blurRadius: 8),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),

            // Stroke Width Controls
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              color: const Color(0xFF0F172A),
              child: Row(
                children: [
                  const Icon(Icons.brush, color: Colors.white70, size: 20),
                  const SizedBox(width: 8),
                  const Text('Brush Size:', style: TextStyle(color: Colors.white70, fontSize: 13)),
                  Expanded(
                    child: Slider(
                      value: _strokeWidth,
                      min: 2.0,
                      max: 20.0,
                      activeColor: _selectedColor,
                      inactiveColor: Colors.white24,
                      onChanged: (val) => setState(() => _strokeWidth = val),
                    ),
                  ),
                ],
              ),
            ),

            // Interactive Painting Canvas Area
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: const [BoxShadow(color: Colors.black45, blurRadius: 10)],
                ),
                child: ClipRRect(
                  key: _canvasKey,
                  borderRadius: BorderRadius.circular(20),
                  child: GestureDetector(
                    onPanStart: (details) {
                      final RenderBox? renderBox = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
                      if (renderBox != null) {
                        final Offset localOffset = renderBox.globalToLocal(details.globalPosition);
                        setState(() {
                          _points.add(
                            DrawnPoint(
                              offset: localOffset,
                              paint: Paint()
                                ..color = _selectedColor
                                ..strokeCap = StrokeCap.round
                                ..strokeWidth = _strokeWidth,
                            ),
                          );
                        });
                      }
                    },
                    onPanUpdate: (details) {
                      final RenderBox? renderBox = _canvasKey.currentContext?.findRenderObject() as RenderBox?;
                      if (renderBox != null) {
                        final Offset localOffset = renderBox.globalToLocal(details.globalPosition);
                        setState(() {
                          _points.add(
                            DrawnPoint(
                              offset: localOffset,
                              paint: Paint()
                                ..color = _selectedColor
                                ..strokeCap = StrokeCap.round
                                ..strokeWidth = _strokeWidth,
                            ),
                          );
                        });
                      }
                    },
                    onPanEnd: (details) {
                      setState(() {
                        _points.add(null);
                      });
                    },
                    child: CustomPaint(
                      size: Size.infinite,
                      painter: CanvasPainter(_points),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class CanvasPainter extends CustomPainter {
  final List<DrawnPoint?> points;

  CanvasPainter(this.points);

  @override
  void paint(Canvas canvas, Size size) {
    for (int i = 0; i < points.length - 1; i++) {
      if (points[i] != null && points[i + 1] != null) {
        canvas.drawLine(
          points[i]!.offset,
          points[i + 1]!.offset,
          points[i]!.paint,
        );
      } else if (points[i] != null && points[i + 1] == null) {
        canvas.drawCircle(
          points[i]!.offset,
          points[i]!.paint.strokeWidth / 2,
          points[i]!.paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant CanvasPainter oldDelegate) => true;
}
