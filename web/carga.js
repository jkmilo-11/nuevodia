// Protección contra clickjacking: NuevoDia no se deja mostrar dentro de un
// iframe de otro sitio (GitHub Pages no permite la cabecera frame-ancestors).
// Si está enmarcada, se intenta abrir en la pestaña completa y, si el
// navegador no lo permite, no se carga la app.
(function () {
  if (window.top === window.self) return;
  try {
    window.top.location.replace(window.self.location.href);
  } catch (e) {
    // El sitio que enmarca puede bloquear la navegación (sandbox).
  }
  document.documentElement.innerHTML = '';
  throw new Error('NuevoDia no se puede mostrar dentro de otro sitio.');
})();

// Quita la pantalla de carga cuando Flutter ya dibujó la app.
window.addEventListener('flutter-first-frame', function () {
  var carga = document.getElementById('carga');
  if (!carga) return;
  carga.style.opacity = '0';
  setTimeout(function () {
    carga.remove();
  }, 300);
});
