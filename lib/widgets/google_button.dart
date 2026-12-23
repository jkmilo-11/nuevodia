import 'package:material_ui/material_ui.dart';

/// Botón para entrar con Google.
class GoogleButton extends StatelessWidget {
  const GoogleButton({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 48,
      child: OutlinedButton.icon(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          foregroundColor: const Color(0xFF1F1F1F),
          side: const BorderSide(color: Color(0xFF747775)),
        ),
        icon: Image.asset('assets/google_g.png', width: 20, height: 20),
        label: const Text('Continuar con Google'),
      ),
    );
  }
}
