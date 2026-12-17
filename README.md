# NuevoDia

**NuevoDia** es una aplicación de finanzas personales hecha con **Flutter**. Sirve para registrar los ingresos y gastos del mes, crear metas de ahorro y recibir un presupuesto y recomendaciones según cómo se está usando el dinero.

Los datos se guardan en una base de datos **SQLite local**, así que la app funciona sin servidor ni conexión a internet. En la web quedan dentro del navegador: si se borran los datos del navegador se pierden, por eso la app permite exportar un respaldo en CSV.

**Pruébala en línea:** [jkmilo-11.github.io/nuevodia](https://jkmilo-11.github.io/nuevodia/) (se publica sola desde `main` con GitHub Actions).

<p align="center">
  <img src="docs/screenshots/login.png" width="200" alt="Pantalla de inicio de sesión">
  <img src="docs/screenshots/panel.png" width="200" alt="Inicio con el resumen del mes">
  <img src="docs/screenshots/gastos.png" width="200" alt="Registro de gastos">
</p>
<p align="center">
  <img src="docs/screenshots/metas-ahorro.png" width="200" alt="Metas de ahorro">
  <img src="docs/screenshots/presupuesto.png" width="200" alt="Presupuesto 50/30/20">
  <img src="docs/screenshots/asesor.png" width="200" alt="Análisis del mes con recomendaciones">
</p>

## Funcionalidades

- **Cuentas de usuario**: registro con confirmación de contraseña (mínimo 8 caracteres con letras y números) e inicio de sesión. Las contraseñas se procesan con PBKDF2-HMAC-SHA256 (600.000 iteraciones) y sal aleatoria, y tras 5 intentos fallidos hay una espera creciente que no se reinicia al recargar. La sesión se mantiene 30 días solo si el usuario lo pide; si no, se cierra al recargar o tras 15 minutos sin uso.
- **Datos cifrados**: cada cuenta tiene una clave de datos (AES-256-GCM) que solo se abre con la contraseña. Montos, descripciones, categorías, metas y el nombre se guardan cifrados; en claro quedan el correo, las fechas y el mes, que se usan para buscar. Si se olvida la contraseña, los datos no se pueden recuperar.
- **Mes a mes**: un selector «‹ Diciembre 2026 ›» permite revisar cualquier mes anterior en el inicio, los gastos, los ingresos y el análisis.
- **Ingresos**: varios ingresos por mes (salario, trabajos extra…), con deducciones opcionales y cálculo del ingreso neto.
- **Gastos**: registro por categoría, descripción, valor y fecha (no se permiten fechas futuras), con filtro por categoría, edición y borrado.
- **Metas de ahorro**: aportes y retiros con fecha e historial; cada movimiento se puede eliminar. Lo ahorrado en el mes se descuenta del dinero disponible.
- **Análisis**: recomendaciones según los números del mes y presupuesto 50/30/20. Cada categoría pertenece a necesidades o deseos.
- **Mi perfil**: exportar un respaldo CSV (se abre en Excel), cambiar la contraseña, cerrar sesión y borrar la cuenta con todos sus datos.
- **Formato colombiano**: montos como `$ 4.050.000`, fechas y calendario en español.
- **Diseño adaptable**: barra de navegación inferior en el teléfono y lateral en pantallas anchas, con el contenido centrado.

## Tecnologías

| Área | Herramientas |
| --- | --- |
| Lenguaje y framework | Dart, Flutter (Material 3), `intl` para el formato en español |
| Base de datos | SQLite con `sqflite` (móvil y escritorio) y `sqflite_common_ffi_web` (web, con WebAssembly) |
| Seguridad | PBKDF2-HMAC-SHA256 (Web Crypto en el navegador, `crypto` en otras plataformas), AES-256-GCM (`pointycastle`), `flutter_secure_storage`, política de seguridad de contenido en `web/index.html` |
| Gráficos | `fl_chart` |
| Calidad | `flutter_test` (servicios, widgets y flujo completo), `flutter_lints`, GitHub Actions |

## Estructura del proyecto

```text
lib/
├── main.dart              # Punto de entrada: idioma, tema y recuperación de la sesión
├── database/              # Base de datos SQLite y sus migraciones numeradas
├── models/                # Usuario, ingreso, gasto, meta, aporte, categoría y resumen del mes
├── services/              # Lógica: cuentas, sesión, ingresos, gastos, metas, resumen y respaldo
├── state/                 # Estado compartido (usuario y mes seleccionado)
├── screens/               # Inicio de sesión, pestañas (inicio, gastos, ingresos, metas, análisis) y perfil
├── widgets/               # Formularios, gráficos y componentes reutilizables
├── theme/                 # Colores y tema de la app
└── utils/                 # Formato de dinero y fechas, mensajes de error, descarga de archivos
test/                      # Pruebas de servicios, formato, widgets y del flujo completo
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
flutter build web --no-web-resources-cdn
```

`--no-web-resources-cdn` publica CanvasKit junto a la app: la política de seguridad de `web/index.html` solo permite cargar recursos del propio sitio.

Los archivos quedan en `build/web/` y se pueden publicar en cualquier hosting estático (GitHub Pages, Netlify, Firebase Hosting…).

### Publicar en Android

Para compilar la versión release de Android hace falta el archivo `android/key.properties` (no se sube al repositorio); sin él la compilación falla, para no publicar por error un APK firmado con la clave de desarrollo. Para probar en un teléfono sin la clave: `ORG_GRADLE_PROJECT_allowDebugSigning=true flutter run --release`.

```properties
storePassword=tu-clave
keyPassword=tu-clave
keyAlias=upload
storeFile=/ruta/a/upload-keystore.jks
```

La [guía de Flutter](https://docs.flutter.dev/deployment/android#sign-the-app) explica cómo crear el archivo `.jks`. El identificador de la app es `co.nuevodia.app`.

## Pruebas

```bash
flutter test      # pruebas unitarias y de widgets
flutter analyze   # análisis estático
```

Las pruebas usan una base de datos SQLite en memoria, así que no tocan los datos reales. En cada pull request, GitHub Actions revisa el formato, ejecuta el análisis y las pruebas, y compila la versión web.

## Próximos pasos

- Mostrar la evolución de varios meses en un mismo gráfico.
- Categorías creadas por el usuario.
- Sincronización opcional en la nube para usar la misma cuenta en varios dispositivos y recuperar la contraseña por correo.

## Autor

Desarrollado por **JK** ([@jkmilo-11](https://github.com/jkmilo-11)).
