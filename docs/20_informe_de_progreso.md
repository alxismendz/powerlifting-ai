# 20. Informe de progreso por deportista (experimental)

Estado (8-dic-2026): implementado en el servidor, el panel y la app. Está
**pendiente de probar en la laptop y en el teléfono** con datos reales. Es
**experimental**: todos los veredictos dependen de umbrales en borrador (sin
validar).

## 1. Qué es

Es un informe que muestra cómo cambia la técnica de cada deportista de una
sesión a otra, por ejercicio. Sirve como apoyo al capítulo de pruebas y
resultados. No reemplaza al protocolo de validación (docs/09) ni a un juez.

- **Datos:** las sesiones y repeticiones que ya guarda cada cuenta
  (`training_sessions`, `repetitions`). Solo se leen. **No se crean tablas ni
  se modifica la base.**
- **Cálculo:** `backend/core/progreso.py`. Es un único módulo que usan el
  servidor y el panel.
- **Acceso:**
  - App: botón **"Mi progreso"**. El deportista ve solo lo suyo. El
    administrador puede elegir a otro deportista.
  - Servidor: `GET /api/v1/progress` y `GET /api/v1/progress/athletes` (este
    último solo para el administrador).
  - Panel de la laptop: pestaña **"Progreso"**, con el botón "Exportar PNG y
    CSV", que guarda los archivos en `informes/progreso/` (carpeta excluida de
    Git porque contiene datos de deportistas).

## 2. Indicadores por sesión

| Indicador | Definición |
|---|---|
| Repetición evaluada | Tiene al menos una regla con veredicto (cumple / no cumple). |
| Repetición sin fallas | Es una repetición evaluada y ninguna de sus reglas está en "no cumple". |
| % sin fallas | Repeticiones sin fallas ÷ repeticiones evaluadas. |
| Tasa de falla de una regla | No cumple ÷ (cumple + no cumple). Los casos "no evaluable" no cuentan. |
| Valor medio | Promedio de la medida de la regla (p. ej. el ángulo). Se incluye también en las medidas de solo referencia, que no reciben veredicto. |

**Umbrales que cambiaron.** Algunos umbrales se ajustaron durante el desarrollo
(por ejemplo, "sin descenso" de la sentadilla pasó de 0,195 a 0,25 el 6 de
diciembre). Para comparar todas las sesiones con el mismo criterio, cada
veredicto se recalcula con el valor guardado y el umbral **vigente** en
`config.yaml`. El informe indica cuántos veredictos cambiaron por esto. Si el
umbral vigente es `null`, la regla pasa a ser solo de referencia.

## 3. Tendencia y proyección

| Paso | Regla |
|---|---|
| Sesión válida | Tiene al menos **3** repeticiones evaluadas. Las demás se muestran en la tabla, pero no cuentan para la tendencia. |
| Tendencia | Requiere al menos **5** sesiones válidas que abarquen al menos un día. Se calcula una recta de mínimos cuadrados del indicador de cada sesión frente a los días transcurridos. Se informa la pendiente por semana con su intervalo de confianza del 95 % (t de Student, n − 2 grados de libertad). |
| Lectura | Si el intervalo queda por completo a favor, se lee "mejora"; si queda en contra, "empeora". Si incluye el 0, se lee **"sin tendencia clara"**. |
| Proyección | Requiere además que las sesiones abarquen al menos **7 días**. El horizonte es el menor entre 28 días y el periodo ya observado, de modo que nunca se extrapola más lejos que lo medido. Se da el valor esperado con su intervalo de predicción del 95 %, recortado a 0–100 % (el informe indica cuando se recortó). Si el valor esperado mismo sale de 0–100 %, no se proyecta, porque una recta no describe un porcentaje fuera de ese rango. |
| Comparación por mitades | Compara la primera mitad de las sesiones válidas con la segunda, agrupando sus repeticiones. Es descriptiva. Con un número impar de sesiones, la sesión central queda fuera. |

Cuando no se cumplen los mínimos, el informe **no muestra** la tendencia ni la
proyección y explica qué falta.

## 4. Limitaciones (para el capítulo de resultados)

- Los umbrales están en borrador: "mejora" significa que hay menos
  repeticiones fuera del umbral provisional, no que la técnica haya mejorado
  según un criterio validado.
- La recta supone un cambio constante. El aprendizaje real suele ser no lineal
  y se estabiliza con el tiempo, por eso el horizonte de la proyección está
  limitado.
- Cada sesión pesa lo mismo, tenga 3 o 15 repeticiones. Además, las sesiones
  del mismo deportista no son independientes entre sí.
- El ángulo de la cámara, la iluminación y la conexión (con datos móviles hay
  menos fotogramas por segundo y aparecen más casos "no evaluable") pueden
  cambiar los veredictos sin que cambie la técnica.
- Los mínimos (3 repeticiones, 5 sesiones, 7 días, 28 días) son decisiones de
  diseño documentadas aquí, no valores tomados de la literatura.

## 5. Exportación para la tesis

El botón del panel crea `informes/progreso/<deportista>_<fecha>/` con:

- `progreso_<ejercicio>.png`: gráfica sobre fondo blanco, lista para el
  documento.
- `sesiones_<ejercicio>.csv`: una fila por sesión con los conteos, las tasas y
  los valores medios de cada regla. Está separado por ";" y en UTF-8, por lo
  que abre directamente en Excel.
- `resumen.txt`: el texto del informe con el método y las limitaciones.

Desde la línea de comandos, el mismo informe está en
`GET /api/v1/progress?user_id=<id>` (como administrador).
