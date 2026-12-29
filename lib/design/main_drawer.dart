// Shared drawer action for root pages, including an embedded Scaffold.
// Shield horizontal controls before joining the gesture arena. A recognizer
// that already owns a pointer cannot be removed by a later provider rebuild.
import 'package:flutter/rendering.dart';
import 'material.dart';

/// Inherited only by the primary navigation stack.
class MainDrawerScope extends InheritedWidget {
  const MainDrawerScope({
    super.key,
    required this.open,
    required this.covered,
    required super.child,
  });
  final bool Function() covered;

  /// Flutter notifies every PopScope on this route. Inspect the mounted
  /// controller content at dispatch, including both halves of the transition.
  static bool covers(BuildContext context) =>
      context.getInheritedWidgetOfExactType<MainDrawerScope>()?.covered() ??
      false;
  final VoidCallback open;
  static void show(BuildContext context) {
    final scope = context.getInheritedWidgetOfExactType<MainDrawerScope>();
    if (scope != null) {
      scope.open();
    } else {
      Scaffold.maybeOf(context)?.openDrawer();
    }
  }

  @override
  bool updateShouldNotify(MainDrawerScope oldWidget) => false;
}

/// Marks protected hit targets without displacing or absorbing their gestures.
class DrawerShield extends SingleChildRenderObjectWidget {
  const DrawerShield({super.key, required super.child});
  @override
  RenderProxyBox createRenderObject(BuildContext context) => _Shield();
}

class _Shield extends RenderProxyBox {}

/// The Material controller is a sibling above the scaffold. Probe only the
/// active hit path, not all offstage tabs or a cached global rectangle.
class DrawerHitGate extends SingleChildRenderObjectWidget {
  const DrawerHitGate({
    super.key,
    required this.protectedAt,
    required super.child,
  });
  final bool Function(Offset) protectedAt;
  @override
  RenderProxyBox createRenderObject(BuildContext context) => _Gate(protectedAt);
  @override
  void updateRenderObject(
    BuildContext context,
    covariant RenderProxyBox renderObject,
  ) {
    (renderObject as _Gate).protectedAt = protectedAt;
  }

  static bool protected(GlobalKey key, Offset global) {
    final box = key.currentContext?.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return true;
    final hit = BoxHitTestResult();
    box.hitTest(hit, position: box.globalToLocal(global));
    return hit.path.any((entry) {
      final target = entry.target;
      return target is _Shield ||
          target is RenderEditable ||
          target is RenderViewport &&
              axisDirectionToAxis(target.axisDirection) == Axis.horizontal;
    });
  }
}

class _Gate extends RenderProxyBox {
  _Gate(this.protectedAt);
  bool Function(Offset) protectedAt;
  @override
  bool hitTest(BoxHitTestResult result, {required Offset position}) =>
      !protectedAt(localToGlobal(position)) &&
      super.hitTest(result, position: position);
}
