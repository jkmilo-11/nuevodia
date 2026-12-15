# NuevoDia 🌞

**NuevoDia** es una aplicación de finanzas personales hecha con **Flutter**. Sirve para registrar los ingresos y gastos del mes, crear metas de ahorro y recibir un presupuesto y recomendaciones según cómo se está usando el dinero.

Los datos se guardan en una base de datos **SQLite local**, así que la app funciona sin servidor ni conexión a internet.

<p align="center">
  <img src="docs/screenshots/login.png" width="200" alt="Pantalla de inicio de sesión">
  <img src="docs/screenshots/panel.png" width="200" alt="Panel principal con gráficos">
  <img src="docs/screenshots/gastos.png" width="200" alt="Registro de gastos">
</p>
<p align="center">
  <img src="docs/screenshots/metas-ahorro.png" width="200" alt="Metas de ahorro">
  <img src="docs/screenshots/presupuesto.png" width="200" alt="Presupuesto inteligente 50/30/20">
  <img src="docs/screenshots/asesor.png" width="200" alt="Recomendaciones del asesor financiero">
</p>

## Funcionalidades

- **Cuentas de usuario**: registro e inicio de sesión. Las contraseñas se guardan con hash PBKDF2-HMAC-SHA256 y sal aleatoria, nunca en texto plano. Opción para recordar el correo en el dispositivo (almacenamiento seguro).
- **Ingresos mensuales**: ingreso bruto y deducciones; la app calcula el ingreso neto. Se pueden editar y eliminar.
- **Gastos**: registro por categoría (alimentación, vivienda, transporte, salud…), descripción, valor y fecha, con historial editable.
- **Metas de ahorro**: crear metas con monto objetivo y fecha límite, registrar aportes y ver el porcentaje de avance.
- **Panel principal**: gráfico de barras de ingresos frente a gastos, gráfico circular por categoría y progreso de ahorro (con `fl_chart`).
- **Presupuesto inteligente**: compara los gastos del mes con la regla 50/30/20 (necesidades, deseos y ahorro) y avisa cuando se supera un límite.
- **Asesor financiero**: resume el mes y genera recomendaciones según el porcentaje de gasto, el dinero disponible y las metas.
- **Campos de dinero con formato**: separadores de miles automáticos mientras se escribe.

## Tecnologías

| Área | Herramientas |
| --- | --- |
| Lenguaje y framework | Dart, Flutter (Material 3) |
| Base de datos | SQLite con `sqflite` (móvil y escritorio) y `sqflite_common_ffi_web` (web, con WebAssembly) |
| Seguridad | `crypto` (PBKDF2-HMAC-SHA256), `flutter_secure_storage` |
| Gráficos | `fl_chart` |
| Calidad | `flutter_test` (pruebas de servicios y widgets), `flutter_lints` |

## Estructura del proyecto

```text
lib/
├── main.dart              # Punto de entrada y tema de la app
├── database/              # Creación y conexión de la base de datos SQLite
├── services/              # Lógica de negocio: auth, ingresos, gastos, metas, presupuesto, asesor
├── screens/               # Pantallas (login, panel, ingresos, gastos, metas, presupuesto, asesor)
├── widgets/               # Componentes reutilizables (tarjetas, formato de moneda…)
└── utils/                 # Utilidades (mensajes de error)
test/                      # Pruebas unitarias y de widgets
```

La app separa la **interfaz** (`screens/`, `widgets/`) de la **lógica y el acceso a datos** (`services/`, `database/`), lo que permite probar los servicios sin abrir la interfaz.

## Cómo ejecutarla

### Requisitos

- [Flutter](https://docs.flutter.dev/get-started/install) estable con Dart 3.14 o superior (`flutter --version` para comprobarlo).
- Google Chrome para la versión web, o un emulador / dispositivo Android o iOS.

### Pasos

```bash
# 1. Clonar el repositorio
git clone https://github.com/jkmilo-11/nuevodia.git
cd nuevodia

# 2. Instalar las dependencias
flutter pub get

# 3. Ejecutar en el navegador
flutter run -d chrome
```

Para ejecutarla en Android o iOS, conecta un dispositivo o abre un emulador y usa `flutter run`. Con `flutter devices` puedes ver los dispositivos disponibles.

La primera vez, crea una cuenta desde **«¿No tienes cuenta? Regístrate»**. Los datos quedan guardados solo en ese navegador o dispositivo.

### Generar la versión web

```bash
flutter build web
```

Los archivos quedan en `build/web/` y se pueden publicar en cualquier hosting estático (GitHub Pages, Netlify, Firebase Hosting…).

## Pruebas

```bash
flutter test      # pruebas unitarias y de widgets
flutter analyze   # análisis estático
```

Las pruebas usan una base de datos SQLite en memoria, así que no tocan los datos reales.

## Próximos pasos

- Exportar los movimientos a CSV o PDF.
- Mostrar el histórico de varios meses en los gráficos.
- Sincronización opcional en la nube para usar la misma cuenta en varios dispositivos.

## Autor

Desarrollado por **JK** ([@jkmilo-11](https://github.com/jkmilo-11)).
