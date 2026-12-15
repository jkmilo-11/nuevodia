import 'package:material_ui/material_ui.dart';

/// Crea [TextEditingController]s que viven exactamente lo mismo que el
/// widget (por ejemplo, un diálogo).
///
/// Si los controladores se liberan justo cuando `showDialog` devuelve su
/// resultado, el diálogo todavía se está animando al cerrarse y Flutter
/// lanza "A TextEditingController was used after being disposed". Con este
/// widget se liberan cuando el diálogo ya salió del árbol.
class TextControllersScope extends StatefulWidget {
  const TextControllersScope({
    super.key,
    required this.initialTexts,
    required this.builder,
  });

  final List<String> initialTexts;
  final Widget Function(
    BuildContext context,
    List<TextEditingController> controllers,
  )
  builder;

  @override
  State<TextControllersScope> createState() => _TextControllersScopeState();
}

class _TextControllersScopeState extends State<TextControllersScope> {
  late final List<TextEditingController> _controllers = [
    for (final text in widget.initialTexts) TextEditingController(text: text),
  ];

  @override
  void dispose() {
    for (final controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.builder(context, _controllers);
}
