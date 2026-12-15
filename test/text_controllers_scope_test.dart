import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:nuevodia/widgets/text_controllers_scope.dart';

void main() {
  testWidgets(
    'los controladores del diálogo se liberan sin errores al cerrarlo',
    (tester) async {
      String? result;

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showDialog<String>(
                  context: context,
                  builder: (dialogContext) => TextControllersScope(
                    initialTexts: const ['inicial'],
                    builder: (context, controllers) => AlertDialog(
                      content: TextField(controller: controllers.single),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(
                            dialogContext,
                            controllers.single.text,
                          ),
                          child: const Text('Aceptar'),
                        ),
                      ],
                    ),
                  ),
                );
              },
              child: const Text('Abrir'),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('inicial'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'nuevo');
      await tester.tap(find.text('Aceptar'));
      await tester.pumpAndSettle();

      expect(result, 'nuevo');
      expect(tester.takeException(), isNull);
    },
  );
}
