# 21. Peso de cada sesión (complemento)

> Complemento **fuera del alcance de la tesis**. Vive en la rama
> `registro-pesos/progreso-cargas`; la rama `etapa-6/continuacion` queda como
> la versión original. No cambia el motor de evaluación técnica.

## Qué hace

* **Historial de sesiones → detalle de una sesión → "Registrar peso de la
  serie"**: el deportista anota el peso de la barra con el que hizo esa serie.
  Las repeticiones se proponen con las que contó la sesión; si el contador
  (experimental) se saltó alguna, se pueden corregir. RPE y notas son
  opcionales. El peso se puede editar o borrar. En la lista del historial se
  ve el peso de cada sesión.
* **Mi progreso**: debajo de la gráfica de técnica, una **gráfica aparte**
  "Peso utilizado" con la carga máxima de cada día y el 1RM estimado, la mejor
  carga, el mejor 1RM estimado y el cambio de la carga máxima entre el primer
  y el último día con peso. Así se ve el peso junto a la evolución técnica,
  pero sin mezclarlos en un mismo indicador.

| Campo | Obligatorio | Rango aceptado (solo descarta errores de escritura) |
|---|---|---|
| Peso (kg) | sí | mayor que 0 y hasta 600 |
| Repeticiones | no (por defecto, las contadas) | 1 a 50 |
| RPE | no | 1 a 10 |
| Notas | no | hasta 200 caracteres |

## 1RM estimado

Fórmula de Epley (1985): `kg × (1 + repeticiones / 30)`; con 1 repetición es
el propio peso. Solo se calcula con series de 1 a 10 repeticiones, porque las
ecuaciones de predicción pierden precisión con muchas repeticiones (LeSuer et
al., 1997). Es una estimación, no un intento máximo real. No se calcula
tendencia estadística ni proyección del peso.

## Servidor

* Tabla nueva `session_loads` (una fila por sesión con peso). No modifica
  ninguna tabla existente; se crea sola al arrancar el servidor.
* `PUT /api/v1/sessions/{id}/load` y `DELETE /api/v1/sessions/{id}/load`.
  `GET /api/v1/sessions` y `GET /api/v1/sessions/{id}` incluyen `load`.
  `GET /api/v1/progress` incluye el bloque `cargas`.
* Privacidad: solo el dueño de la sesión o el administrador pueden anotar o
  borrar el peso. Al eliminar la cuenta se borra también.
* Cálculos en `backend/core/cargas.py` (solo biblioteca estándar).
* Una primera versión de esta rama usaba una tabla `training_loads` con un
  botón aparte; se reemplazó por esta. Si esa tabla quedó en una base de
  pruebas, está vacía y no se usa.

## Volver a la versión original

Cambiar de rama a `etapa-6/continuacion`, reiniciar el servidor e instalar el
APK de esa rama. La tabla `session_loads` queda en la base sin usarse y no
afecta al resto del sistema.

## Referencias

* Epley, B. (1985). *Poundage chart*. Boyd Epley Workout. Lincoln, NE.
* LeSuer, D. A., McCormick, J. H., Mayhew, J. L., Wasserstein, R. L., &
  Arnold, M. D. (1997). The accuracy of prediction equations for estimating
  1-RM performance in the bench press, squat, and deadlift. *Journal of
  Strength and Conditioning Research, 11*(4), 211–213.
