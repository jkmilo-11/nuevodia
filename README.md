# NuevoDia

**NuevoDia** es una aplicación de finanzas personales hecha con **Flutter**. Sirve para llevar el control diario de lo que entra y lo que sale, saber cuánto dinero queda disponible y crear metas de ahorro.

Los datos se guardan en una base de datos **SQLite local**, así que la app funciona sin servidor ni conexión a internet (Android solo la usa para entrar con Google y saber si hay una versión nueva). En la web quedan dentro del navegador: si se borran los datos del navegador se pierden, por eso la app permite guardar un respaldo en CSV y volver a importarlo.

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

- **Cuentas de usuario**: registro con confirmación de contraseña (mínimo 8 caracteres con letras y números) e inicio de sesión. Las contraseñas se procesan con PBKDF2-HMAC-SHA256 (600.000 iteraciones) y sal aleatoria, y tras 5 intentos fallidos hay una espera creciente que no se reinicia al recargar. Al recargar la web hay que volver a entrar.
- **Entrar con Google** (Android): crea una cuenta sin contraseña o se conecta a la que ya tenga ese correo. Supabase solo confirma quién es la persona; ingresos, gastos y metas no salen del teléfono. La clave de los datos queda protegida por el almacén seguro del teléfono, así que en otro teléfono se empieza de cero o se importa un respaldo.
- **Bloqueo automático**: la app se bloquea tras 5 minutos sin uso y, en el teléfono, al salir de ella. Se desbloquea con la huella, el rostro o el PIN del teléfono, con la contraseña o con Google, y se sigue donde se iba.
- **Datos cifrados**: cada cuenta tiene una clave de datos (AES-256-GCM) que se abre con la contraseña o, si se activa, con una sesión guardada en el teléfono que se usa tras confirmar la huella o el PIN y vence a los 30 días. Montos, descripciones, categorías, metas y el nombre se guardan cifrados; en claro quedan el correo, las fechas y el mes, que se usan para buscar. Si se olvida la contraseña, los datos no se pueden recuperar.
- **Mes a mes**: un selector «‹ Diciembre 2026 ›» permite revisar cualquier mes anterior en el inicio, los gastos, los ingresos y el análisis.
- **Saldo disponible**: saldo inicial + ingresos − gastos − lo apartado en metas. Se acumula de un mes a otro.
- **Botón +**: en Inicio, para registrar un ingreso o un gasto.
- **Ingresos**: cada uno con su fecha y su tipo, activo (se trabaja para ganarlo) o pasivo (llega sin trabajar).
- **Gastos**: por categoría, descripción, valor y fecha. Para registrar el primero hace falta un ingreso o un saldo inicial, y la app avisa si un gasto supera el saldo.
- **Tipo de dinero**: cada ingreso y gasto indica si fue en efectivo, Nequi, Bancolombia, Nu u otro banco que escriba el usuario. Sirve para filtrar el historial, y el análisis muestra lo que entró y salió con cada uno.
- **Historial**: Gastos e Ingresos agrupan los movimientos por día, con búsqueda, filtros, edición y borrado que se puede deshacer.
- **Metas de ahorro**: aportes y retiros con fecha e historial; cada movimiento se puede eliminar. Lo ahorrado en el mes se descuenta del dinero disponible.
- **Análisis**: lo que entró, salió y quedó hoy, en la semana y en el mes; cuánto se puede gastar hoy para llegar a fin de mes; gasto por día comparado con el mes anterior; ingresos activos y pasivos; recomendaciones y una guía 50/30/20 opcional.
- **Informe mensual**: cuánto se ganó, gastó, ahorró y sobró en cualquier mes, con PDF para compartir o descargar.
- **Aviso de versión nueva** (Android): la app consulta en GitHub si hay una versión más reciente y ofrece descargarla. No envía datos del usuario.
- **Mi perfil**: saldo inicial, respaldo CSV (en el teléfono se envía por correo; en la web se descarga), importar un respaldo sin repetir movimientos, cambiar la contraseña, cerrar sesión y borrar la cuenta con todos sus datos.
- **Formato colombiano**: montos como `$ 4.050.000`, fechas y calendario en español.
- **Diseño adaptable**: barra de navegación inferior en el teléfono y lateral en pantallas anchas, con el contenido centrado.

## Tecnologías

| Área | Herramientas |
| --- | --- |
| Lenguaje y framework | Dart, Flutter (Material 3), `intl` para el formato en español |
| Base de datos | SQLite con `sqflite` (móvil y escritorio) y `sqflite_common_ffi_web` (web, con WebAssembly) |
| Seguridad | PBKDF2-HMAC-SHA256 (Web Crypto en el navegador, `crypto` en otras plataformas), AES-256-GCM (`pointycastle`), `flutter_secure_storage`, política de seguridad de contenido en `web/index.html` |
| Archivos | `share_plus` (enviar el respaldo o el informe), `file_selector` (importar) y `pdf` (informe mensual) |
| Teléfono | `local_auth` (huella o PIN), `http`, `package_info_plus` y `url_launcher` (aviso de versión nueva) |
| Inicio con Google | `google_sign_in_android` y Supabase Auth (por su API REST) |
| Gráficos | `fl_chart` |
| Calidad | `flutter_test` (servicios, widgets y flujo completo), `flutter_lints`, GitHub Actions |

## Estructura del proyecto

```text
lib/
├── main.dart              # Punto de entrada: idioma, tema y recuperación de la sesión
├── config.dart            # Datos públicos de Supabase y Google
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

### Entrar con Google

El botón aparece cuando `googleWebClientId`, en `lib/config.dart`, tiene un valor. Hace falta:

1. En Google Cloud, un cliente OAuth de tipo **Aplicación web** (su id es `googleWebClientId`) y otro de tipo **Android**, con el paquete `co.nuevodia.app` y la huella SHA-1 de la clave de firma.
2. En Supabase, **Authentication → Providers → Google** activado con el id y el secreto del cliente web. El secreto solo va en Supabase, nunca en el repositorio.

### Publicar una versión nueva del APK

1. Sube `version` en `pubspec.yaml`, tanto el nombre como el número: de `2.4.0+6` a `2.5.0+7`.
2. Compila con `flutter build apk --release --split-per-abi`, siempre con la misma clave. Con otra clave, Android no deja actualizar.
3. Crea un release en GitHub con la etiqueta `v2.5.0` y adjunta solo `app-arm64-v8a-release.apk`.

Las apps instaladas muestran el aviso en Inicio la próxima vez que se abran.

## Pruebas

```bash
flutter test      # pruebas unitarias y de widgets
flutter analyze   # análisis estático
```

Las pruebas usan una base de datos SQLite en memoria, así que no tocan los datos reales. En cada pull request, GitHub Actions revisa el formato, ejecuta el análisis y las pruebas, y compila la versión web.

## Próximos pasos

- Leer recibos y facturas electrónicas con la cámara.
- Mostrar la evolución de varios meses en un mismo gráfico.
- Categorías creadas por el usuario.

## Autor

Desarrollado por **JK** ([@jkmilo-11](https://github.com/jkmilo-11)).
