import 'package:material_ui/material_ui.dart';

import 'common.dart';

/// Siluetas que se muestran mientras cargan los datos, con la forma de lo
/// que va a aparecer. El brillo se apaga si el teléfono pide menos
/// animaciones.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, required this.child});

  /// Inicio: saldo, cuatro tarjetas y un gráfico.
  factory Skeleton.dashboard({Key? key}) => Skeleton(
    key: key,
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBox(width: 180, height: 26),
        SizedBox(height: 16),
        SkeletonBox(height: 120),
        SizedBox(height: 12),
        _TileRow(),
        SizedBox(height: 10),
        _TileRow(),
        SizedBox(height: 16),
        SkeletonBox(height: 220),
      ],
    ),
  );

  /// Historial o metas: una tarjeta de total y varias filas.
  factory Skeleton.list({Key? key}) => Skeleton(
    key: key,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SkeletonBox(height: 72),
        const SizedBox(height: 16),
        const SkeletonBox(width: 120, height: 16),
        const SizedBox(height: 10),
        for (var i = 0; i < 5; i++) ...[
          const SkeletonBox(height: 68),
          const SizedBox(height: 10),
        ],
      ],
    ),
  );

  final Widget child;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
    lowerBound: 0.45,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.stop();
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Cargando',
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: ResponsiveBody(
          child: FadeTransition(opacity: _controller, child: widget.child),
        ),
      ),
    );
  }
}

class SkeletonBox extends StatelessWidget {
  const SkeletonBox({super.key, this.width, required this.height});

  final double? width;
  final double height;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width ?? double.infinity,
      height: height,
      decoration: BoxDecoration(
        color: Colors.grey.shade300,
        borderRadius: BorderRadius.circular(12),
      ),
    );
  }
}

class _TileRow extends StatelessWidget {
  const _TileRow();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: SkeletonBox(height: 68)),
        SizedBox(width: 10),
        Expanded(child: SkeletonBox(height: 68)),
      ],
    );
  }
}
