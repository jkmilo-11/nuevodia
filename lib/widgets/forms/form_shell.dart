import 'package:material_ui/material_ui.dart';

/// Estructura común de los formularios en hoja inferior: título, campos,
/// error del servidor (si lo hay) y botón principal.
class FormShell extends StatelessWidget {
  const FormShell({
    super.key,
    required this.formKey,
    required this.title,
    required this.children,
    required this.submitLabel,
    required this.saving,
    required this.onSubmit,
    this.error,
  });

  final GlobalKey<FormState> formKey;
  final String title;
  final List<Widget> children;
  final String submitLabel;
  final bool saving;
  final VoidCallback onSubmit;
  final String? error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Form(
      key: formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 20),
          for (final child in children) ...[child, const SizedBox(height: 14)],
          if (error != null) ...[
            Text(error!, style: TextStyle(color: scheme.error)),
            const SizedBox(height: 14),
          ],
          SizedBox(
            height: 48,
            child: FilledButton(
              onPressed: saving ? null : onSubmit,
              child: saving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(submitLabel),
            ),
          ),
        ],
      ),
    );
  }
}
