import 'dart:math';

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

/// A list whose items are never cut by an edge: one that no longer fits shrinks away before it
/// gets there, and when the list stops, an item starts exactly at the top.
class WholeList extends StatefulWidget {
  const WholeList({super.key, required this.children, this.padding = EdgeInsets.zero});
  final List<Widget> children;
  final EdgeInsets padding;
  @override
  State<WholeList> createState() => WholeListState();
}

class WholeListState extends State<WholeList> {
  final _scroll = ScrollController();
  final _items = <GlobalKey>[];

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// Where the list has to be for item [i] to start at the top.
  double? _start(int i) {
    final box = _items[i].currentContext?.findRenderObject();
    if (box == null || !_scroll.hasClients) return null;
    return RenderAbstractViewport.of(box).getOffsetToReveal(box, 0).offset.clamp(0.0, _scroll.position.maxScrollExtent);
  }

  /// Brings item [i] to the top.
  void show(int i) => _go(_start(i));

  void _go(double? to) {
    if (to == null || (to - _scroll.offset).abs() < 1) return;
    _scroll.animateTo(to, duration: const Duration(milliseconds: 420), curve: Curves.easeInOutCubic);
  }

  bool _stopped(ScrollEndNotification n) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients || _scroll.position.isScrollingNotifier.value) return;
      final at = _scroll.offset;
      if (at >= _scroll.position.maxScrollExtent - 1) return;
      final starts = [for (var i = 0; i < widget.children.length; i++) ?_start(i)];
      if (starts.isEmpty) return;
      final best = starts.reduce((a, b) => (a - at).abs() <= (b - at).abs() ? a : b);
      // Inside an item higher than the screen people read where they stopped.
      if ((best - at).abs() < _scroll.position.viewportDimension * .6) _go(best);
    });
    return false;
  }

  @override
  Widget build(BuildContext context) {
    while (_items.length < widget.children.length) {
      _items.add(GlobalKey());
    }
    return NotificationListener<ScrollEndNotification>(
      onNotification: _stopped,
      child: SingleChildScrollView(
        controller: _scroll, padding: widget.padding,
        child: Column(children: [
          for (final (i, w) in widget.children.indexed) _Whole(key: _items[i], child: w),
        ]),
      ),
    );
  }
}

class _Whole extends SingleChildRenderObjectWidget {
  const _Whole({super.key, super.child});
  @override
  RenderObject createRenderObject(BuildContext context) => _RenderWhole(Scrollable.of(context).position);
  @override
  void updateRenderObject(BuildContext context, _RenderWhole renderObject) => renderObject.position = Scrollable.of(context).position;
}

class _RenderWhole extends RenderProxyBox {
  _RenderWhole(this._position);
  ScrollPosition _position;
  set position(ScrollPosition p) {
    if (p == _position) return;
    if (attached) _position.removeListener(markNeedsPaint);
    _position = p;
    if (attached) p.addListener(markNeedsPaint);
    markNeedsPaint();
  }

  @override
  void attach(PipelineOwner owner) {
    super.attach(owner);
    _position.addListener(markNeedsPaint);
  }

  @override
  void detach() {
    _position.removeListener(markNeedsPaint);
    super.detach();
  }

  @override
  bool get alwaysNeedsCompositing => child != null;

  /// How much of it fits (1: all), and whether it is leaving over the top.
  (double, bool) get _fits {
    if (!_position.hasPixels || !_position.hasViewportDimension || size.height == 0) return (1, false);
    final top = RenderAbstractViewport.of(this).getOffsetToReveal(this, 0).offset - _position.pixels, room = _position.viewportDimension;
    final seen = min(top + size.height, room) - max(top, 0);
    return ((seen / min(size.height, room)).clamp(0.0, 1.0), top < 0);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    final (fits, up) = _fits;
    // Half a pixel is not worth a layer that trembles.
    if (fits > .995) return super.paint(context, offset);
    final shown = ((fits - .5) / .5).clamp(0.0, 1.0);
    if (shown == 0) return;
    // It keeps to the part of the list that is left for it.
    final hold = Offset(size.width / 2, up ? size.height : 0);
    final m = Matrix4.translationValues(hold.dx, hold.dy, 0)..scaleByDouble(fits, fits, 1, 1)..translateByDouble(-hold.dx, -hold.dy, 0, 1);
    context.pushOpacity(offset, (shown * 255).round(), (c, o) => c.pushTransform(true, o, m, super.paint));
  }

  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) => _fits.$1 > .8 && super.hitTest(result, position: position);
}
