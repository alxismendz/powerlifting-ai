/// Versiones de la app ("0.3.0" + número de compilación) y su comparación.
///
/// Las versiones publicadas en GitHub usan etiquetas `android-vX.Y.Z` o
/// `android-vX.Y.Z+N`. Si la etiqueta no trae el número de compilación, se
/// compara solo X.Y.Z.
library;

class VersionApp implements Comparable<VersionApp> {
  const VersionApp(this.partes, [this.compilacion]);

  /// [mayor, menor, parche].
  final List<int> partes;

  /// Número de compilación (versionCode de Android), si se conoce.
  final int? compilacion;

  static final RegExp _patron = RegExp(r'^v?(\d+)(?:\.(\d+))?(?:\.(\d+))?(?:\+(\d+))?$');

  /// Lee "0.3.0", "v0.3.0", "0.3.0+3" o una etiqueta "android-v0.3.0".
  /// Devuelve null si el texto no es una versión.
  static VersionApp? leer(String texto) {
    var t = texto.trim();
    if (t.startsWith(prefijoEtiqueta)) t = t.substring(prefijoEtiqueta.length);
    final m = _patron.firstMatch(t);
    if (m == null) return null;
    int parte(int i) => int.parse(m.group(i) ?? '0');
    final n = m.group(4);
    return VersionApp([parte(1), parte(2), parte(3)], n == null ? null : int.parse(n));
  }

  /// Prefijo de las etiquetas de GitHub que corresponden a la app Android.
  static const String prefijoEtiqueta = 'android-';

  String get nombre => partes.join('.');

  @override
  int compareTo(VersionApp otra) {
    for (var i = 0; i < 3; i++) {
      final d = partes[i].compareTo(otra.partes[i]);
      if (d != 0) return d;
    }
    // Mismo X.Y.Z: solo decide el número de compilación si ambos lo tienen.
    if (compilacion != null && otra.compilacion != null) {
      return compilacion!.compareTo(otra.compilacion!);
    }
    return 0;
  }

  bool esMasNuevaQue(VersionApp otra) => compareTo(otra) > 0;

  @override
  String toString() => compilacion == null ? nombre : '$nombre+$compilacion';
}
